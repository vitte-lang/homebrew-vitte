# Troubleshooting

## Build tools are missing

Run:

```sh
vitte doctor --verbose
```

Homebrew installs QBE, Python, and OpenSSL for the Vitte driver. A native Vitte program also needs a host C compiler, assembler, and linker. On macOS, install the Xcode Command Line Tools if `cc` or the Apple linker is unavailable. On Linux, install the distribution's compiler/build toolchain.

The `vitte` wrapper prepends the active Homebrew `python@3.14` and `openssl@4` executable directories to `PATH`. This keeps Python package management on a supported Python version and uses OpenSSL with Ed25519 verification support instead of a system LibreSSL executable. If a dependency is missing, run `brew reinstall python@3.14 openssl@4` and check that the same Homebrew `brew` command is available on `PATH`.

## Homebrew cannot link over an existing file

A separate manual install may already own `/usr/local/bin/vitte` or `/usr/local/bin/vittec`, especially on Intel macOS. Do not use `brew link --overwrite` if you need to preserve those files. The formula's versioned keg can be used directly:

```sh
"$(brew --prefix vitte)/bin/vitte" --version
"$(brew --prefix vitte)/bin/vittec" --version
```

For a clean command-path switch, remove the old manual installation with its documented uninstaller, then run `brew link vitte`. Homebrew uninstall does not remove or alter that manual installation.

## Package registry errors

Use a project directory with a `vitte.toml` manifest and check the registry with:

```sh
vitte doctor
vitte search core
vitte info core
```

Registry archives are independent source packages. Package verification failure should be treated as an integrity error; do not bypass archive or signature verification. `vitte uninstall` also refuses to remove a dependency while installed packages still require it; remove dependents first.

## Bottle unavailable

Homebrew can build from the pinned source when no matching bottle is published:

```sh
brew tap vitte-lang/vitte
brew trust vitte-lang/vitte
brew install --build-from-source vitte
```

Do not force a bottle tagged for another platform. Check `brew info vitte` and the [release record](compatibility.md) for the tags actually available.

## Formula is from an untrusted tap

Homebrew requires explicit trust before it evaluates a formula from a non-official tap. Trust the Vitte tap, then install the formula by its short name:

```sh
brew trust vitte-lang/vitte
brew install vitte
```

Tap trust authorizes Homebrew to load every current and future formula, cask, and external command in `vitte-lang/vitte`. Formula-specific trust is narrower but requires the canonical formula name: `brew trust --formula vitte-lang/vitte/vitte`.
