#!/usr/bin/env python3
"""Exercise the installed Vitte package manager against its public registry."""

from __future__ import annotations

import pathlib
import re
import shutil
import subprocess
import sys
import tempfile


def run(args: list[str], cwd: pathlib.Path, *, check: bool = True) -> subprocess.CompletedProcess[str]:
    print("+", " ".join(args), flush=True)
    # Commands are passed as an argv list; do not invoke a shell or interpolate registry data.
    result = subprocess.run(args, cwd=cwd, text=True, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, shell=False)
    print(result.stdout, end="", flush=True)
    if check and result.returncode:
        raise subprocess.CalledProcessError(result.returncode, args, result.stdout)
    return result


def package_is_listed(output: str, package: str) -> bool:
    package_name = re.escape(package)
    return re.search(rf"(?im)^\s*{package_name}(?:\s|$)", output) is not None


def main() -> int:
    vitte = shutil.which("vitte")
    if not vitte:
        print("registry smoke test: vitte is not on PATH", file=sys.stderr)
        return 2

    with tempfile.TemporaryDirectory(prefix="vitte-homebrew-registry-") as temporary:
        root = pathlib.Path(temporary)
        run([vitte, "new", "homebrew-smoke"], root)
        project = root / "homebrew-smoke"

        for package in ("core", "io", "math"):
            run([vitte, "install", package], project)

        listed = run([vitte, "list"], project).stdout
        for package in ("core", "io", "math"):
            if not package_is_listed(listed, package):
                raise RuntimeError(f"registry list omitted installed package {package!r}")
            run([vitte, "verify", package], project)

        run([vitte, "update"], project)

        source = project / "src/main.vit"
        source.write_text(
            """#import <core/assert>
#import <io/buffer>
#import <math/absolute>

proc main()
    mut bytes: u32[4] = [0, 0, 0, 0]
    mut length: i32 = 0
    const status: i32 = buffer_append_byte(&mut bytes[0], 4, &mut length, 65)
    core_assert(status == BUFFER_OK)
    core_assert(length == 1)
    core_assert(bytes[0] == 65)
    core_assert(math_abs_i32(-17) == 17)
    println("Homebrew registry smoke test passed")
""",
            encoding="utf-8",
        )
        output = run([vitte, "run"], project).stdout
        if "Homebrew registry smoke test passed\n" not in output:
            raise RuntimeError("imported-package program did not print its expected result")

        blocked = run([vitte, "uninstall", "core"], project, check=False)
        if blocked.returncode == 0 or "required by direct dependencies" not in blocked.stdout:
            raise RuntimeError("uninstall did not protect a dependency used by IO and Math")

        for package in ("math", "io", "core"):
            run([vitte, "uninstall", package], project)

        remaining = run([vitte, "list"], project).stdout.lower()
        if any(package_is_listed(remaining, package) for package in ("core", "io", "math")):
            raise RuntimeError("one or more smoke-test packages remain installed")

    print("registry smoke test: install, verify, update, import, native run, and uninstall passed")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
