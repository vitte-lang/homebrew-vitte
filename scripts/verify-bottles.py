#!/usr/bin/env python3
"""Validate Homebrew bottle JSON, filenames, platform tags, and archive hashes."""

from __future__ import annotations

import argparse
import hashlib
import json
import pathlib
import re
import sys
import tarfile
from datetime import datetime, timezone


def formula_metadata(formula_path: pathlib.Path) -> tuple[str, str, int]:
    content = formula_path.read_text(encoding="utf-8")
    version = re.search(r'^\s*version\s+["\']([^"\']+)["\']\s*$', content, re.MULTILINE)
    revision = re.search(r'^\s*revision\s+(\d+)\s*$', content, re.MULTILINE)
    source = re.search(r'^\s*url\s+["\'][^"\']*/archive/([0-9a-f]{40})\.tar\.gz["\']\s*$', content, re.MULTILINE)
    if not version or not source:
        raise ValueError("formula needs a literal version and a commit-pinned GitHub source archive")
    return version.group(1), source.group(1), int(revision.group(1)) if revision else 0


def target_for(tag: str, bottle: dict) -> tuple[str, str]:
    tab = bottle.get("tab", {})
    built_on = tab.get("built_on", {})
    os_name = str(built_on.get("os", "")).lower()
    os_version = str(built_on.get("os_version", "")).lower()
    host_os = f"{os_name} {os_version}"
    machine_arch = str(tab.get("arch", "")).lower()

    # Homebrew's macOS tags include release codenames (for example tahoe),
    # while Linux tags end in _linux. Classify from the tag and reject only
    # contradictory host metadata so codenames are not mistaken for unknown OSes.
    if tag.endswith("_linux"):
        if host_os and not any(token in host_os for token in ("linux", "ubuntu", "debian", "fedora")):
            raise ValueError(f"Linux platform tag conflicts with host metadata: {tag}, {host_os}")
        target_os = "linux"
        if tag.startswith(("aarch64_", "arm64_")) and machine_arch in {"arm64", "aarch64"}:
            target_arch = "aarch64"
        elif tag.startswith("x86_64_") and machine_arch == "x86_64":
            target_arch = "x86_64"
        else:
            raise ValueError(f"Linux platform tag and architecture disagree: {tag}, {machine_arch}")
    elif tag.startswith("arm64_") or tag.startswith("x86_64_"):
        if "linux" in host_os:
            raise ValueError(f"macOS platform tag conflicts with Linux host metadata: {tag}, {host_os}")
        target_os = "macos"
        if tag.startswith("arm64_") and machine_arch in {"arm64", "aarch64"}:
            target_arch = "arm64"
        elif tag.startswith("x86_64_") and machine_arch == "x86_64":
            target_arch = "x86_64"
        else:
            raise ValueError(f"macOS platform tag and architecture disagree: {tag}, {machine_arch}")
    else:
        raise ValueError(f"unsupported bottle platform tag: {tag}")

    if target_os == "linux" and not tag.endswith("_linux"):
        raise ValueError(f"Linux bottle has an unexpected platform tag: {tag}")
    return target_os, target_arch


def verify_payload(archive_path: pathlib.Path) -> None:
    with tarfile.open(archive_path, mode="r:gz") as archive:
        names = [member.name.lstrip("./") for member in archive.getmembers()]

    required = (
        "bin/vitte",
        "bin/vitte-real",
        "bin/vittec",
        "libexec/vitte-private/python3",
        "lib/vitte/vitte.c",
        "lib/vitte/vitte_io.c",
        "lib/vitte/vitte.h",
        "lib/vitte/cli/vitte_cli.py",
        "lib/vitte/cli/vitte_packages.py",
        "share/man/man1/vitte.1",
        "share/man/man1/vittec.1",
        "share/vitte/completions/bash/vitte",
        "share/vitte/completions/zsh/_vitte",
        "share/vitte/completions/fish/vitte.fish",
    )
    missing = [suffix for suffix in required if not any(name.endswith(suffix) for name in names)]
    if missing:
        raise ValueError(f"{archive_path}: required Homebrew payload paths are missing: {', '.join(missing)}")

    forbidden = re.compile(
        r"(?:^|/)(?:package/(?:core|io|math|json)|shoebill(?:-editor)?|vfd-e|vittesh|editors|extensions)(?:/|$)",
        re.IGNORECASE,
    )
    found = [name for name in names if forbidden.search(name)]
    if found:
        raise ValueError(f"{archive_path}: optional package/editor payload is present: {', '.join(found)}")


def read_bottle(json_path: pathlib.Path, formula_version: str, formula_revision: int = 0, *, normalize_filename: bool = False) -> dict:
    data = json.loads(json_path.read_text(encoding="utf-8"))
    if len(data) != 1:
        raise ValueError(f"{json_path}: expected exactly one formula entry")
    full_name, entry = next(iter(data.items()))
    if full_name != "vitte-lang/vitte/vitte":
        raise ValueError(f"{json_path}: bottle was not generated from the official tap identity ({full_name})")
    formula = entry.get("formula", {})
    bottle_version = formula.get("pkg_version")
    bottle_revision = formula.get("revision")
    if formula_revision:
        if bottle_revision is not None:
            revision_matches = bottle_revision == formula_revision and bottle_version == formula_version
        else:
            revision_matches = bottle_version == f"{formula_version}_{formula_revision}"
    else:
        revision_matches = bottle_revision in (None, 0) and bottle_version == formula_version
    if formula.get("name") != "vitte" or not revision_matches:
        raise ValueError(f"{json_path}: bottle formula/version does not match vitte {formula_version}")

    bottle_meta = entry.get("bottle", {})
    tags = bottle_meta.get("tags", {})
    if len(tags) != 1:
        raise ValueError(f"{json_path}: a native runner must produce exactly one bottle platform tag")
    tag, metadata = next(iter(tags.items()))
    filename = metadata.get("filename")
    if not filename:
        raise ValueError(f"{json_path}: bottle JSON does not name its archive")
    local_filename = metadata.get("local_filename") or filename
    local_path = json_path.parent / local_filename
    remote_path = json_path.parent / filename
    expected_hash = str(metadata.get("sha256", "")).lower()
    if not re.fullmatch(r"[0-9a-f]{64}", expected_hash):
        raise ValueError(f"{json_path}: bottle JSON does not contain a valid SHA-256")

    candidates = [path for path in dict.fromkeys((local_path, remote_path)) if path.is_file()]
    if not candidates:
        raise ValueError(f"{json_path}: expected bottle archive is missing (looked for {local_path} and {remote_path})")

    matching = [
        path for path in candidates
        if hashlib.sha256(path.read_bytes()).hexdigest() == expected_hash
    ]
    if not matching:
        observed = ", ".join(f"{path.name}={hashlib.sha256(path.read_bytes()).hexdigest()}" for path in candidates)
        raise ValueError(f"{json_path}: no bottle archive matches SHA-256 {expected_hash} ({observed})")
    archive_path = remote_path if remote_path in matching else matching[0]

    if normalize_filename and archive_path != remote_path:
        if remote_path.exists():
            remote_path.unlink()
        archive_path.rename(remote_path)
        archive_path = remote_path
    if normalize_filename and local_path != remote_path and local_path.exists():
        local_path.unlink()

    actual_hash = hashlib.sha256(archive_path.read_bytes()).hexdigest()
    if actual_hash != expected_hash:
        raise ValueError(f"{archive_path}: SHA-256 does not match the bottle JSON")

    verify_payload(archive_path)

    target_os, target_arch = target_for(tag, metadata)
    return {
        "os": target_os,
        "arch": target_arch,
        "tag": tag,
        "asset": archive_path.name,
        "sha256": actual_hash,
        "json": json_path.name,
        "root_url": bottle_meta.get("root_url", ""),
        "cellar": bottle_meta.get("cellar", ""),
    }


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("--formula", default="Formula/vitte.rb")
    parser.add_argument("--all", action="store_true", help="require one bottle for each of the four supported host targets")
    parser.add_argument("--expected-os", choices=("macos", "linux"))
    parser.add_argument("--expected-arch", choices=("arm64", "aarch64", "x86_64"))
    parser.add_argument("--output", type=pathlib.Path)
    parser.add_argument("--normalize-filenames", action="store_true", help="rename brew bottle's local archive to its HTTP release filename")
    args = parser.parse_args()

    try:
        version, source_commit, revision = formula_metadata(pathlib.Path(args.formula))
        bottles = [
            read_bottle(path, version, revision, normalize_filename=args.normalize_filenames)
            for path in sorted(pathlib.Path.cwd().glob("vitte--*.bottle.json"))
        ]
        if args.all:
            expected = {("macos", "arm64"), ("macos", "x86_64"), ("linux", "x86_64"), ("linux", "aarch64")}
            actual = {(item["os"], item["arch"]) for item in bottles}
            if actual != expected or len(bottles) != 4:
                raise ValueError(f"expected exactly four distinct native bottles {sorted(expected)}; found {sorted(actual)}")
        else:
            if len(bottles) != 1:
                raise ValueError(f"expected one native bottle in this matrix job; found {len(bottles)}")
            item = bottles[0]
            if args.expected_os and item["os"] != args.expected_os:
                raise ValueError(f"runner produced {item['os']} bottle, expected {args.expected_os}")
            if args.expected_arch:
                expected_arch = "arm64" if args.expected_arch == "aarch64" and item["os"] == "macos" else args.expected_arch
                if item["arch"] != expected_arch:
                    raise ValueError(f"runner produced {item['arch']} bottle, expected {expected_arch}")

        release_version = f"{version}_{revision}" if revision else version
        release_url = f"https://github.com/vitte-lang/homebrew-vitte/releases/download/v{release_version}"
        for item in bottles:
            if item["root_url"].rstrip("/") != release_url:
                raise ValueError(f"{item['json']}: root URL does not match the versioned Homebrew release")
            cellar = item["cellar"]
            if not isinstance(cellar, str) or cellar not in {"any", "any_skip_relocation"}:
                raise ValueError(
                    f"{item['json']}: bottle cellar must be 'any' or 'any_skip_relocation', "
                    f"got {cellar!r}"
                )

        lines = [
            "Vitte Homebrew Bottle Manifest",
            f"Formula version: {version}",
            f"Formula revision: {revision}",
            f"Source commit: {source_commit}",
            f"Generated (UTC): {datetime.now(timezone.utc).isoformat(timespec='seconds')}",
        ]
        for item in sorted(bottles, key=lambda row: (row["os"], row["arch"])):
            target = f"{item['os']} {item['arch']}"
            lines.extend((f"", f"Target: {target}", f"Homebrew tag: {item['tag']}", f"Asset: {item['asset']}", f"SHA-256: {item['sha256']}", f"JSON: {item['json']}"))
        output = "\n".join(lines) + "\n"
        if args.output:
            args.output.write_text(output, encoding="utf-8")
        print(output, end="")
    except (OSError, ValueError, json.JSONDecodeError) as error:
        print(f"bottle validation failed: {error}", file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
