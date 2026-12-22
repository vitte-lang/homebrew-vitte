class Vitte < Formula
  desc "Native compiler and package manager for the Vitte programming language"
  homepage "https://vitte-lang.org/"
  url "https://github.com/vitte-lang/vitte/archive/22a0f6c31e2f34c4933c6eba00e12c46f68c47d8.tar.gz"
  version "1.0_12.2026"
  sha256 "52c3dbe90aa44f14489a880b1d698c84dc1cf89ae64d7d5feaae1aa089d19c94"
  license :cannot_represent # VitteFoundation Public License 1.0
  revision 3

  depends_on "openssl@4"
  depends_on "python@3.14"
  depends_on "qbe"

  def install
    if !OS.mac? && !OS.linux?
      odie "Vitte Homebrew builds are supported on macOS and Linux"
    end

    target_arch = if Hardware::CPU.arm?
      "aarch64"
    elsif Hardware::CPU.intel?
      "x86_64"
    else
      odie "Vitte Homebrew builds support only arm64 and x86_64 hosts"
    end

    cflags = [ENV.cflags, "-O2", "-pipe", "-std=c11", "-D_XOPEN_SOURCE=700", "-Iinclude", "-Wall", "-Wextra",
              "-Werror", "-pedantic", "-Wno-unused-parameter"].join(" ")

    # Build the compiler and POSIX driver for the native Homebrew host.
    # Upstream source archives may contain tracked object files from another host.
    system "make", "clean"
    system "make", "CC=#{ENV.cc}", "CFLAGS=#{cflags}", "LDFLAGS=#{ENV.ldflags}",
           "ARCH=#{target_arch}", "DEFAULT_TARGET=#{target_arch}",
           ".bin/vittec", ".bin/vitte"

    bin.install ".bin/vittec"
    bin.install ".bin/vitte" => "vitte-real"
    python_shim_bin = libexec/"vitte-private"
    python_shim_bin.mkpath
    python_opt_bin = formula_opt_bin("python@3.14")
    python_executable = python_opt_bin/"python3.14"
    (python_shim_bin/"python3").make_symlink(python_executable.relative_path_from(python_shim_bin))
    (bin/"vitte").write <<~EOS
      #!/bin/sh
      set -eu

      script_dir=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
      PATH="#{opt_prefix}/libexec/vitte-private:#{python_opt_bin}:$PATH"
      brew_command=$(command -v brew || true)
      if [ -n "$brew_command" ]; then
        openssl_prefix=$("$brew_command" --prefix openssl@4 2>/dev/null || true)
        if [ -n "$openssl_prefix" ] && [ -x "$openssl_prefix/bin/openssl" ]; then
          PATH="$openssl_prefix/bin:$PATH"
        fi
        export PATH
      fi

      case ${1:-} in
        -V|--version|version) ;;
        *)
          if ! command -v python3 >/dev/null 2>&1; then
            echo "vitte: Homebrew Python 3.14 is required; reinstall the python@3.14 dependency" >&2
            exit 127
          fi
          ;;
      esac

      exec "$script_dir/vitte-real" "$@"
    EOS
    chmod 0755, bin/"vitte"

    # The driver locates the hosted runtime and Python package-manager helpers
    # relative to Homebrew's linked bin/lib directories, including custom prefixes.
    (lib/"vitte").install "rt/vitte.c", "rt/vitte_io.c", "rt/vitte.h", "VERSION"
    cli = lib/"vitte/cli"
    cli.install "scripts/vitte_cli.py", "scripts/vitte_packages.py"
    public_keys = Dir["scripts/package-keys/*.pem"]
    (cli/"package-keys").install public_keys unless public_keys.empty?

    (share/"doc/vitte").install "CLI_SYSTEM.md", "PACKAGE_MANAGER.md", "STDLIB.md"

    # Keep generated completions inside this keg so a previous manual install's
    # standard completion files are never overwritten during brew link.
    completions = pkgshare/"completions"
    %w[bash zsh fish].each { |shell| (completions/shell).mkpath }
    (completions/"bash/vitte").write Utils.safe_popen_read(bin/"vitte", "completion", "bash")
    (completions/"zsh/_vitte").write Utils.safe_popen_read(bin/"vitte", "completion", "zsh")
    (completions/"fish/vitte.fish").write Utils.safe_popen_read(bin/"vitte", "completion", "fish")

    man1.mkpath
    (man1/"vitte.1").write <<~'EOS'
      .TH VITTE 1
      .SH NAME
      vitte \- Vitte compiler driver and package manager
      .SH SYNOPSIS
      .B vitte
      [global-options] command [arguments]
      .SH DESCRIPTION
      The driver checks, builds, and runs Vitte programs, manages project dependencies, and reports host toolchain information. Native builds use QBE, a C compiler, assembler, linker, and the installed Vitte runtime.
      .SH COMMANDS
      .TP
      .B check [SOURCE ...]
      Check source code without linking a native executable.
      .TP
      .B build [SOURCE ...]
      Compile and link a native program.
      .TP
      .B run [SOURCE ...]
      Build and execute a native program.
      .TP
      .B install NAME[@VERSION]
      Install a project dependency from the configured Vitte registry.
      .TP
      .B update [NAME]
      Update locked project dependency versions within their constraints.
      .TP
      .B list
      List project-installed dependencies.
      .TP
      .B uninstall NAME
      Remove a project dependency.
      .TP
      .B doctor [--verbose]
      Inspect the installed compiler, runtime, QBE, and C toolchain.
      .SH ENVIRONMENT
      .TP
      .B VITTE_ROOT
      Override the installed runtime root.
      .TP
      .B VITTE_PATH
      Add module search roots.
      .TP
      .B VITTE_CC, VITTE_QBE
      Select the native C compiler and QBE executable.
      .SH SEE ALSO
      vittec(1)
    EOS

    (man1/"vittec.1").write <<~'EOS'
      .TH VITTEC 1
      .SH NAME
      vittec \- Vitte language frontend compiler
      .SH SYNOPSIS
      .B vittec
      [options] source.vit [source.vitl ...]
      .SH DESCRIPTION
      vittec parses and type-checks Vitte source and can emit the QBE intermediate representation used by the Vitte driver. Use vitte for native compile-and-link workflows.
      .SH OPTIONS
      .TP
      .B -v
      Print the compiler version.
      .TP
      .B -h
      Print command usage.
      .TP
      .B --check
      Check source without emitting a native executable.
      .TP
      .B --emit-ir
      Emit QBE intermediate representation.
      .TP
      .B --editor-json
      Check all input sources and write the versioned semantic snapshot as JSON to standard output, including bounded nested type shapes and root import-use and name-collision facts. This is a batch whole-input interface; it does not preserve compiler state across requests.
      .TP
      .B --editor-query LINE CHARACTER
      Check one source file and return the compiler-resolved symbol or field at the zero-based source position, checked postfix-expression result types, and known references in loaded module units. Each uncached query performs a full semantic pass; references are not a workspace-wide importer graph.
      .TP
      .B --source-map-output PATH
      Write Vitte source locations for generated procedures to a version 1 sidecar file for the output program.
      .SH SEE ALSO
      vitte(1)
    EOS
  end

  def caveats
    <<~EOS
      Bash, Zsh, and Fish completion files are installed under:
        #{pkgshare}/completions

      They are kept in the versioned keg to avoid replacing completion files
      from an existing manual installation. Add the shell-specific file to
      your shell setup if automatic completion is required.
    EOS
  end

  test do
    release_version = revision.positive? ? "#{version}_#{revision}" : version.to_s
    assert_equal "vittec #{release_version}", shell_output("#{bin}/vitte --version").strip
    assert_equal "vittec #{release_version}", shell_output("#{bin}/vittec -v").strip
    assert_path_exists lib/"vitte/vitte.c"
    assert_path_exists lib/"vitte/cli/vitte_packages.py"
    assert_path_exists formula_opt_bin("openssl@4")/"openssl"
    assert_path_exists bin/"vitte-real"
    assert_match "Python 3.14", shell_output("#{libexec}/vitte-private/python3 --version")
    assert_path_exists man1/"vitte.1"
    assert_path_exists pkgshare/"completions/bash/vitte"
    assert_path_exists pkgshare/"completions/zsh/_vitte"
    assert_path_exists pkgshare/"completions/fish/vitte.fish"

    source = testpath/"hello.vit"
    source.write <<~VITTE
      proc main()
          println("Homebrew Vitte smoke test")
    VITTE
    assert_equal "Homebrew Vitte smoke test\n", shell_output("#{bin}/vitte run #{source}")
  end
end
