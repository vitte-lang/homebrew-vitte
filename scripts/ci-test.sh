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

brew update
brew tap vitte-lang/vitte
tap_root=$(brew --repository vitte-lang/vitte)
cp "$repo_root/Formula/vitte.rb" "$tap_root/Formula/vitte.rb"
brew trust --formula "$formula_name"
brew style "$tap_root/Formula/vitte.rb"
brew audit --strict "$formula_name"

if [[ "${CREATE_BOTTLE:-0}" == 1 ]]; then
  : "${RELEASE_ASSET_ROOT:?RELEASE_ASSET_ROOT is required when CREATE_BOTTLE=1}"
  brew install --build-bottle "$formula_name"
else
  brew install --build-from-source "$formula_name"
fi

brew test --verbose "$formula_name"
python3 "$repo_root/scripts/registry-smoke.py"

compiler_bin="$(brew --prefix vitte)/bin/vittec"
driver_bin="$(brew --prefix vitte)/bin/vitte"
file_description=$(file -b "$compiler_bin")
echo "Installed compiler: $compiler_bin"
echo "Executable format: $file_description"
if [[ "$TARGET_OS" == macos ]]; then
  reported_arch=$(lipo -archs "$compiler_bin")
  if [[ "$reported_arch" != "$binary_arch" ]]; then
    echo "Mach-O architecture mismatch: expected $binary_arch, got $reported_arch" >&2
    exit 1
  fi
  file "$driver_bin" "$compiler_bin"
else
  if [[ "$binary_arch" == aarch64 ]]; then
    grep -q 'ARM aarch64' <<<"$file_description"
  else
    grep -q 'x86-64' <<<"$file_description"
  fi
  readelf -h "$compiler_bin" | sed -n '/Class:/p; /Machine:/p'
fi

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
  brew bottle --json --root-url "$RELEASE_ASSET_ROOT" "$formula_name"
  python3 "$repo_root/scripts/verify-bottles.py" \
    --expected-os "$TARGET_OS" --expected-arch "$TARGET_ARCH" --normalize-filenames
fi

brew upgrade "$formula_name"
brew uninstall "$formula_name"
if [[ -x "$driver_bin" || -x "$compiler_bin" ]]; then
  echo "Homebrew uninstall left a compiler executable linked in the prefix" >&2
  exit 1
fi

echo "Homebrew source, package registry, architecture, compiler tests, upgrade, and uninstall checks passed for $TARGET_OS/$TARGET_ARCH"
