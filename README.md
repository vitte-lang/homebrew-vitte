# Homebrew tap for Vitte

This tap installs the current Vitte compiler and command line package manager from a source snapshot pinned by commit and SHA-256. The formula builds for the native Homebrew host; it does not download the macOS `.pkg` or reuse a binary built for another machine.

## Install

```sh
brew tap vitte-lang/vitte
brew trust vitte-lang/vitte
brew install vitte
vitte --version
vittec --version
vitte doctor
```

To update:

```sh
brew update
brew upgrade vitte
```

To remove the Homebrew installation:

```sh
brew uninstall vitte
brew untap vitte-lang/vitte
```

Uninstalling this formula removes only its Homebrew keg and links. It does not remove projects, project-local packages, registry caches, or a separately installed copy under another prefix.

## Supported build hosts

The formula selects the host architecture and currently targets macOS `arm64` and `x86_64`, and Linux `aarch64` and `x86_64`. Source builds use Homebrew's `qbe`, `python@3.14`, and `openssl@4` dependencies. The driver prefers Homebrew's Python and OpenSSL executables so package management can verify Ed25519 signatures consistently across hosts. Running native programs also requires a working host C compiler, assembler, and linker (`cc`, `as`, and the platform linker); macOS users may need Xcode Command Line Tools, and Linux users may need their distribution's build tools.

Homebrew bottles are published only for target tags produced and checked by the release matrix. See [the compatibility record](docs/compatibility.md) for per-target evidence and release assets. A platform without a published bottle can still build this formula from its pinned source with Homebrew.

## Installed files

The formula installs `vittec`, the `vitte` driver, the package-manager Python helpers, the required C runtime files, package verification keys, generated manual pages, and shell completion files. It does not bundle Core, IO, Math, JSON, editor programs, editor extensions, or other optional packages. Those packages are installed per project from the Vitte registry, for example:

```sh
mkdir sample && cd sample
vitte init
vitte install core
vitte install io
vitte install math
vitte list
vitte update
```

The completion files live under `$(brew --prefix vitte)/share/vitte/completions/{bash,zsh,fish}` in the versioned keg. Keeping them there avoids replacing files from a pre-existing manual install. Source the matching file from your shell startup configuration if you want completions enabled.

## Compiler semantic snapshots

`vittec --editor-json SOURCE...` performs the compiler's ordinary parse and semantic check, then writes a versioned JSON snapshot of resolved scopes and symbols to standard output. The `1.0_12.2026_3` source pinned by this formula includes bounded nested type shapes and root import-use and name-collision facts. `vittec --editor-query LINE CHARACTER SOURCE` resolves a symbol or field at one zero-based source position and returns checked expression types and known references in loaded module units. Each uncached query still performs a full semantic pass, and the reference set is not a workspace-wide importer graph. See the [editor API reference](https://vitte-lang.org/tools/compiler-editor-api/) for response schemas and limitations.

## Build and validate the formula locally

```sh
brew tap vitte-lang/vitte
brew trust vitte-lang/vitte
brew style Formula/vitte.rb
brew audit --strict vitte
brew install --build-from-source vitte
brew test vitte
```

The formula test compiles and runs a Vitte program through QBE and the native C toolchain. The CI matrix additionally runs the upstream compiler suite, checks the produced executable format and architecture, and exercises package install, verify, update, and uninstall against the official registry.

## Releases and bottles

Tagged releases build native Homebrew bottles on the supported macOS and Linux runners. A release is created only after all four source builds and smoke tests pass. CI checks the bottle archives against the SHA-256 values in their Homebrew JSON metadata, uploads the validated assets to a GitHub Release, then merges the generated bottle metadata into `Formula/vitte.rb`.

See [build instructions](docs/building.md), [compatibility evidence](docs/compatibility.md), [release procedure](docs/releasing.md), and [troubleshooting](docs/troubleshooting.md).
