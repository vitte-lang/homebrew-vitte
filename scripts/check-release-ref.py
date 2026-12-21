#!/usr/bin/env python3
"""Reject release tags that do not match the reviewed, current main formula."""

from __future__ import annotations

import argparse
import re
import subprocess
import sys


def git(*args: str) -> str:
    return subprocess.run(
        ["git", *args],
        check=True,
        text=True,
        stdout=subprocess.PIPE,
        stderr=subprocess.PIPE,
        shell=False,
    ).stdout


def formula_fields(ref: str) -> tuple[str, str, str, str, str]:
    contents = git("show", f"{ref}:Formula/vitte.rb")
    version = re.search(r'^\s*version\s+["\']([^"\']+)["\']\s*$', contents, re.MULTILINE)
    revision = re.search(r'^\s*revision\s+(\d+)\s*$', contents, re.MULTILINE)
    source = re.search(
        r'^\s*url\s+["\'](https://github\.com/vitte-lang/vitte/archive/([0-9a-f]{40})\.tar\.gz)["\']\s*$',
        contents,
        re.MULTILINE,
    )
    checksum = re.search(r'^\s*sha256\s+["\']([0-9a-f]{64})["\']\s*$', contents, re.MULTILINE)
    if not version or not source or not checksum:
        raise ValueError(f"{ref} formula lacks a literal version, pinned source commit, or SHA-256")
    without_bottle, bottle_blocks = re.subn(r"(?ms)^  bottle do\n.*?^  end\n", "", contents)
    if bottle_blocks > 1:
        raise ValueError(f"{ref} formula has more than one generated bottle block")
    formula_revision = int(revision.group(1)) if revision else 0
    release_version = f"{version.group(1)}_{formula_revision}" if formula_revision else version.group(1)
    return release_version, version.group(1), source.group(1), checksum.group(1), without_bottle


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("--tag-sha", required=True)
    parser.add_argument("--tag-name", required=True)
    parser.add_argument("--main-ref", default="origin/main")
    args = parser.parse_args()

    try:
        subprocess.run(
            ["git", "merge-base", "--is-ancestor", args.tag_sha, args.main_ref],
            check=True,
            stdout=subprocess.DEVNULL,
            stderr=subprocess.PIPE,
            shell=False,
        )
        tagged_workflow = git("show", f"{args.tag_sha}:.github/workflows/release.yml")
        main_workflow = git("show", f"{args.main_ref}:.github/workflows/release.yml")
        if tagged_workflow != main_workflow:
            raise ValueError("tagged release workflow differs from the workflow reviewed on current main")

        tagged = formula_fields(args.tag_sha)
        current = formula_fields(args.main_ref)
        if tagged[:4] != current[:4]:
            raise ValueError("tagged formula version/source/checksum differ from current main")
        if tagged[4] != current[4]:
            raise ValueError("tagged formula implementation differs from current main outside generated bottle metadata")
        if args.tag_name != f"v{current[0]}":
            raise ValueError(f"tag {args.tag_name!r} does not match formula version {current[0]!r}")
    except (OSError, ValueError, subprocess.CalledProcessError) as error:
        print(f"release ref rejected: {error}", file=sys.stderr)
        return 1

    print(f"release ref accepted: {args.tag_name} is reviewed on main and matches {current[0]}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
