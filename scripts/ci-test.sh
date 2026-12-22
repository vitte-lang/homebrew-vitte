#!/usr/bin/env bash
set -euo pipefail

repo_root=$(CDPATH='' cd -- "$(dirname -- "$0")/.." && pwd)
formula_name=vitte-lang/vitte/vitte

case "${TARGET_OS:-}:${TARGET_ARCH:-}" in
  macos:arm64) platform_config=macos; vitte_arch=aarch64; binary_arch=arm64 ;;
  macos:x86_64) platform_config=macos; vitte_arch=x86_64; binary_arch=x86_64 ;;
  linux:aarch64) platform_config=linux; vitte_arch=aarch64; binary_arch=aarch64 ;;
  linux:x86_64) platform_config=linux; vitte_arch=x86_64; binary_arch=x86_64 ;;
  *) echo "Unsupported CI target: ${TARGET_OS:-unset}/${TARGET_ARCH:-unset}" >&2; exit 2 ;;
esac

actual_os=$(uname -s)
actual_arch=$(uname -m)
if [[ "$TARGET_OS" == macos && "$actual_os" != Darwin ]] || [[ "$TARGET_OS" == linux && "$actual_os" != Linux ]]; then
  echo "Runner OS mismatch: expected $TARGET_OS, got $actual_os" >&2
  exit 1
fi
if [[ "$TARGET_ARCH" == arm64 && "$actual_arch" != arm64 ]] || [[ "$TARGET_ARCH" == aarch64 && "$actual_arch" != aarch64 ]] || [[ "$TARGET_ARCH" == x86_64 && "$actual_arch" != x86_64 ]]; then
  echo "Runner architecture mismatch: expected $TARGET_ARCH, got $actual_arch" >&2
  exit 1
fi

verify_installed_architecture() {
  local compiler_path description reported_arch
  compiler_path=$(brew --prefix vitte)/bin/vittec
  description=$(file -b "$compiler_path")
  echo "Installed compiler: $compiler_path"
  echo "Executable format: $description"
  if [[ "$TARGET_OS" == macos ]]; then
    reported_arch=$(lipo -archs "$compiler_path")
    if [[ "$reported_arch" != "$binary_arch" ]]; then
      echo "Mach-O architecture mismatch: expected $binary_arch, got $reported_arch" >&2
      return 1
    fi
    file "$(brew --prefix vitte)/bin/vitte" "$compiler_path"
  else
    if [[ "$binary_arch" == aarch64 ]]; then
      grep -q 'ARM aarch64' <<<"$description"
    else
      grep -q 'x86-64' <<<"$description"
    fi
    readelf -h "$compiler_path" | sed -n '/Class:/p; /Machine:/p'
  fi
}

brew update
brew tap vitte-lang/vitte
tap_root=$(brew --repository vitte-lang/vitte)
formula_path="$tap_root/Formula/vitte.rb"
cp "$repo_root/Formula/vitte.rb" "$formula_path"
brew trust --formula "$formula_name"
brew style "$formula_path"
brew audit --strict "$formula_name"

upgrade_fixture=$(mktemp "${RUNNER_TEMP:-${TMPDIR:-/tmp}}/vitte-old-formula.XXXXXX")
python3 - "$repo_root/Formula/vitte.rb" "$upgrade_fixture" <<'PY'
import pathlib
import re
import sys

source = pathlib.Path(sys.argv[1]).read_text(encoding="utf-8")
fixture, count = re.subn(r'(?m)^  version "[^"]+"$', '  version "0.0.0"', source, count=1)
if count != 1:
    raise SystemExit("could not create the synthetic older Homebrew upgrade fixture")
pathlib.Path(sys.argv[2]).write_text(fixture, encoding="utf-8")
PY
cp "$upgrade_fixture" "$formula_path"
brew trust --formula "$formula_name"
brew install --build-from-source "$formula_name"

# The tap's former 0.1.1 release has no reliable native assets on all four
# platforms. Build the exact pinned source once as version 0.0.0 so brew
# upgrade exercises a real installed older receipt without claiming that an
# older compiler release was tested.
cp "$repo_root/Formula/vitte.rb" "$formula_path"
brew trust --formula "$formula_name"
brew upgrade --build-from-source "$formula_name"

# The upstream source-tree test suite invokes openssl directly rather than
# through the installed Homebrew wrapper. Prefer Homebrew's supported Python
# and OpenSSL before the host's older Python or system LibreSSL.
vitte_python_bin="$(brew --prefix vitte)/libexec/vitte-private"
brew_python_bin="$(brew --prefix python@3.14)/bin"
brew_openssl_bin="$(brew --prefix openssl@4)/bin"
PATH="$vitte_python_bin:$brew_python_bin:$brew_openssl_bin:$PATH"
export PATH
python_version=$(python3 --version)
if [[ "$python_version" != "Python 3.14."* ]]; then
  echo "Vitte Homebrew tests require Python 3.14; found: $python_version" >&2
  exit 1
fi
echo "$python_version"
openssl_version=$(openssl version)
if [[ "$openssl_version" != OpenSSL* ]]; then
  echo "Ed25519 package tests require Homebrew OpenSSL; found: $openssl_version" >&2
  exit 1
fi
echo "Package signature verifier: $(command -v openssl) ($openssl_version)"

brew test --verbose "$formula_name"
python3 "$repo_root/scripts/registry-smoke.py"

verify_installed_architecture

source_ref=$(sed -nE 's#^[[:space:]]*url "https://github.com/vitte-lang/vitte/archive/([0-9a-f]{40})\.tar\.gz"$#\1#p' "$repo_root/Formula/vitte.rb")
if [[ ! "$source_ref" =~ ^[0-9a-f]{40}$ ]]; then
  echo "Could not extract the pinned Vitte source commit from the formula" >&2
  exit 1
fi
source_dir=$(mktemp -d "${RUNNER_TEMP:-${TMPDIR:-/tmp}}/vitte-source.XXXXXX")
git clone --filter=blob:none --no-checkout https://github.com/vitte-lang/vitte.git "$source_dir"
git -C "$source_dir" checkout --detach "$source_ref"
cp "$source_dir/configs/$platform_config.mk" "$source_dir/config.mk"
make -C "$source_dir" clean
make -C "$source_dir" -j2 ARCH="$vitte_arch" DEFAULT_TARGET="$vitte_arch" check

if [[ "${CREATE_BOTTLE:-0}" == 1 ]]; then
  : "${RELEASE_ASSET_ROOT:?RELEASE_ASSET_ROOT is required when CREATE_BOTTLE=1}"
  brew uninstall "$formula_name"
  brew install --build-bottle "$formula_name"
  brew test --verbose "$formula_name"
  brew bottle --json --root-url "$RELEASE_ASSET_ROOT" "$formula_name"
  python3 "$repo_root/scripts/verify-bottles.py" \
    --expected-os "$TARGET_OS" --expected-arch "$TARGET_ARCH" --normalize-filenames

  local_bottle_json=$(mktemp "${RUNNER_TEMP:-${TMPDIR:-/tmp}}/vitte-local-bottle.XXXXXX")
  python3 - "$local_bottle_json" <<'PY'
import json
import pathlib
import sys

bottle_files = sorted(pathlib.Path.cwd().glob("vitte--*.bottle.json"))
if len(bottle_files) != 1:
    raise SystemExit(f"expected exactly one native bottle JSON, found {len(bottle_files)}")
metadata = json.loads(bottle_files[0].read_text(encoding="utf-8"))
entry = next(iter(metadata.values()))
entry["bottle"]["root_url"] = pathlib.Path.cwd().resolve().as_uri()
pathlib.Path(sys.argv[1]).write_text(json.dumps(metadata, indent=2) + "\n", encoding="utf-8")
PY
  brew bottle --merge --write --no-commit "$local_bottle_json"
  brew uninstall "$formula_name"
  brew install --force-bottle "$formula_name"
  brew test --verbose "$formula_name"
  python3 "$repo_root/scripts/registry-smoke.py"
  verify_installed_architecture
fi

compiler_bin="$(brew --prefix vitte)/bin/vittec"
driver_bin="$(brew --prefix vitte)/bin/vitte"
brew uninstall "$formula_name"
if [[ -x "$driver_bin" || -x "$compiler_bin" ]]; then
  echo "Homebrew uninstall left a compiler executable linked in the prefix" >&2
  exit 1
fi

echo "Homebrew source, package registry, architecture, compiler tests, upgrade, and uninstall checks passed for $TARGET_OS/$TARGET_ARCH"
