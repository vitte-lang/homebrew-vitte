# Homebrew Vitte Tap

Official Homebrew tap to install the Vitte compiler from the
[upstream GitHub repository](https://github.com/vitte-lang/vitte).

## Install

```sh
brew tap vitte-lang/vitte
brew install vitte-lang/vitte/vitte
```

## Upgrade

```sh
brew update
brew upgrade vitte-lang/vitte/vitte
```

## Portable packages (Linux and macOS)

Local archives: `vitte-0.1.1-portable-linux-amd64.tar.gz` (Linux x86-64)
and `vitte-0.1.1-macos-arm64.tar.gz` (macOS Apple Silicon).
Extract the archive, enter its directory containing `install.sh`, then run:

```sh
sudo sh ./install.sh
# Or install under your home directory:
PREFIX="$HOME/.local" sh ./install.sh
```

The installer includes Vim, Emacs, Nano and Geany resources plus Bash, Zsh
and Fish completions in their standard `share/` directories. See `INSTALL.txt`
for editor activation and custom-prefix configuration. Add the prefix's `bin`
directory to `PATH`. Portable execution from the extracted archive still works.

Run `python3 scripts/prepare-portable-packages.py` to rebuild these local
archives with integrations and regenerate their `.sha256` files. These
repacked archives have different checksums from upstream release assets.

## Verify

```sh
vitte --version
vitte-installer-doctor
```

## Notes

- Current release: [Vitte 0.1.1](https://github.com/vitte-lang/vitte/releases/tag/v0.1.1).
- The formula uses the official release compiler on macOS ARM64 and Linux
  x86-64, with SHA-256 verification, and stages resources from the matching
  tagged source archive. Other architectures build the compiler from source.
  Python 3 is installed by Homebrew for staging; source builds and compiling
  Vitte programs require a C compiler.
- The upstream installer staging script supplies `vitte`, `vittec`, the
  installation doctor, runtime, modules, headers, documentation, examples,
  and editor resources. Shell completions are installed for Bash, Zsh, and Fish.
- The formula also installs Vim, Emacs, Nano and Geany integrations into
  Homebrew's shared directories; `brew info vitte-lang/vitte/vitte` shows
  Nano activation and Geany snippet instructions.
- Upstream restarted version numbering from the former `2.0.0` package to
  `0.1.1`; the formula's version scheme allows `brew upgrade` to migrate it.
- Upstream now uses the VitteFoundation Public License 1.0; see the release's
  `LICENSE` file for its terms.
