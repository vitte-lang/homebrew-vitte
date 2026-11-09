class Vitte < Formula
  desc "Native compiler for the Vitte programming language"
  homepage "https://github.com/vitte-lang/vitte"
  url "https://github.com/vitte-lang/vitte/archive/refs/tags/v0.1.1.tar.gz"
  sha256 "987bf28a16b33b2572134ef3bd2507d6b6e5a50a6ebdc8af905f096235e7b8b6"
  license :cannot_represent # VitteFoundation Public License 1.0
  # Upstream restarted version numbering after the former 2.0.0 package.
  version_scheme 1

  depends_on "python@3.14" => :build

  def install
    system "make", "MODE=release", "CC=#{ENV.cc}", "all"

    platform = OS.mac? ? "macos" : "linux"
    arch = Hardware::CPU.arm? ? "arm64" : "amd64"
    system "sh", "scripts/stage-installer-payload.sh", "stage", platform, arch, "unix"
    prefix.install Dir["stage/usr/local/*"]

    # Resolve resources inside this keg when invoked through Homebrew symlinks.
    %w[vitte vittec vitte-installer-doctor].each do |command|
      inreplace bin/command,
                "prefix=${VITTE_INSTALL_PREFIX:-${bindir%/bin}}",
                "prefix=${VITTE_INSTALL_PREFIX:-#{prefix}}"
    end

    bash_completion.install "completions/bash/vitte"
    zsh_completion.install "completions/zsh/_vitte"
    fish_completion.install "completions/fish/vitte.fish"
  end

  test do
    assert_match "vitte #{version}", shell_output("#{bin}/vitte --version")
    assert_match "vitte #{version}", shell_output("#{bin}/vittec --version")
    system bin/"vitte-installer-doctor"
  end
end
