# Building from source

The formula source URL is a Git commit archive from `vitte-lang/vitte`; its SHA-256 is recorded next to the URL in `Formula/vitte.rb`. This avoids dependence on mutable branches or the separately distributed macOS installer.

## Host requirements

- Homebrew on macOS or Linux.
- A supported 64-bit host: macOS `arm64` or `x86_64`, Linux `aarch64` or `x86_64`.
- The Homebrew formula dependencies `qbe`, `python@3.14`, and `openssl@4`.
- A working host C compiler, assembler, and linker for building native Vitte programs. These are platform toolchain requirements, not compiler binaries bundled by the formula.

## Build with Homebrew

```sh
brew tap vitte-lang/vitte
brew trust vitte-lang/vitte
brew install --build-from-source vitte
brew test vitte
vitte doctor
```

Homebrew chooses the host architecture. The formula explicitly maps Homebrew ARM hosts to Vitte's `aarch64` target and Intel hosts to `x86_64`; it rejects other CPU families instead of silently producing a mismatched compiler.

The installed `vittec` supports `--editor-json` for a versioned whole-input semantic snapshot:

```sh
vittec --editor-json src/main.vit > semantic.json
```

The command checks the complete input and writes resolved compiler scopes and symbols to standard output. `--editor-query` resolves a symbol or field at one zero-based source position and returns checked expression types and known references in loaded module units:

```sh
vittec --editor-query 12 8 src/main.vit
```

Each query requires one complete source file and performs a full semantic pass. Invalid or incomplete input does not return partial results, and references are not a workspace-wide importer graph. The compiler does not preserve parser or semantic state between queries. See the [compiler editor API reference](https://vitte-lang.org/tools/compiler-editor-api/) for the response schema and limitations.

## Build and run a program

```sh
cat > hello.vit <<'VITTE'
proc main()
    println("Hello from Vitte")
VITTE

vitte run hello.vit
```

The driver uses QBE to generate native code and the host C toolchain to assemble and link the program. `vitte doctor` checks these host tools and runs a temporary native smoke test.

## Package-manager smoke test

The Homebrew CI test creates a clean project, installs Core, IO, and Math from the official registry, lists and verifies the installed source archives, runs `vitte update`, and compiles a consumer that imports `io/buffer` and `math/absolute`. It confirms that removing Core while IO and Math depend on it is rejected, then removes Math, IO, and Core in dependency order. This validates package-manager operation without embedding those packages in the Homebrew keg.

CI also installs a temporary Homebrew receipt with version `0.0.0`, built from the same pinned source, then replaces it with the formula's actual version using `brew upgrade --build-from-source`. This exercises Homebrew's upgrade and relinking path. It does not claim that a previous Vitte compiler release was built or tested.

Before running the upstream source-tree test suite, CI places Homebrew Python 3.14 and OpenSSL 4 ahead of system tools on `PATH`. The package-manager signature tests invoke `openssl` directly; this avoids using a system LibreSSL build without the required Ed25519 `pkeyutl -rawin` support.

## Homebrew bottle build

Only a native runner may create a bottle for its own macOS or Linux platform tag. CI runs:

```sh
brew tap vitte-lang/vitte
brew trust vitte-lang/vitte
brew install --build-bottle vitte
brew test vitte
brew bottle --json --root-url "$RELEASE_ASSET_ROOT" vitte
```

`brew bottle` performs Homebrew's relocatability checks and emits a tar archive plus JSON metadata. The validator accepts Homebrew's `any` and `any_skip_relocation` cellar values; both record a bottle that Homebrew can safely install into any Cellar. Homebrew gives the local archive a double-hyphen filename and records a single-hyphen HTTP filename in the JSON; the release workflow renames the archive to that recorded remote filename. It compares each archive's actual SHA-256 with the JSON before making any asset public. Cross-compiled archives and manually labelled tarballs are not treated as Homebrew bottles.

Each matrix job also merges a temporary copy of its bottle metadata with a local file URL, installs the resulting archive using `brew install --force-bottle`, runs the formula test and registry smoke test again, checks the executable architecture, and uninstalls it. The uploaded JSON retains the official GitHub Release URL.
