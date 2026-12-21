#!/usr/bin/env bash
set -euo pipefail

installer_commit=6e00322e1cb8d4a9f048a35857771ab8a3f4eb00
installer_sha256=1a3e980f037257256f665a6dd3a67091d6f760e62459ea73c1bbd2e454c6530b
installer_url="https://raw.githubusercontent.com/Homebrew/install/${installer_commit}/install.sh"
temporary_dir=$(mktemp -d "${RUNNER_TEMP:-${TMPDIR:-/tmp}}/homebrew-installer.XXXXXX")
trap 'rm -rf "$temporary_dir"' EXIT
installer_path="$temporary_dir/install.sh"

curl --fail --location --silent --show-error --proto '=https' --tlsv1.2 \
  --output "$installer_path" "$installer_url"
printf '%s  %s\n' "$installer_sha256" "$installer_path" | sha256sum --check --status
NONINTERACTIVE=1 /bin/bash "$installer_path"
