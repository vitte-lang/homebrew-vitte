class Vitte < Formula
  desc "Native compiler for the Vitte programming language"
  homepage "https://github.com/vitte-lang/vitte"
  url "https://github.com/vitte-lang/vitte/archive/refs/tags/v0.1.1.tar.gz"
  sha256 "987bf28a16b33b2572134ef3bd2507d6b6e5a50a6ebdc8af905f096235e7b8b6"
  license :cannot_represent # VitteFoundation Public License 1.0
  revision 2
  # Upstream restarted version numbering after the former 2.0.0 package.
  version_scheme 1

  depends_on "python@3.14" => :build

  on_macos do
    on_arm do
      resource "native-compiler" do
        url "https://github.com/vitte-lang/vitte/releases/download/v0.1.1/vitte-0.1.1-macos-arm64.pkg"
        sha256 "de990088d2f4a4b0953e4b12b9dee7d55254eb6de13e6fa20c854e6f55c2ccfe"
      end
    end
  end

  on_linux do
    on_intel do
      resource "native-compiler" do
        url "https://github.com/vitte-lang/vitte/releases/download/v0.1.1/vitte-0.1.1-portable-linux-amd64.tar.gz"
        sha256 "1926958317b20368f491508337b49b4d8896cf9eac1453bed397c06947349375"
      end
    end
  end

  def install
    if (OS.mac? && Hardware::CPU.arm?) || (OS.linux? && Hardware::CPU.intel?)
      resource("native-compiler").stage do
        if OS.mac?
          # Expand the upstream payload without running package scripts.
          system "/usr/sbin/pkgutil", "--expand-full", "vitte-#{version}-macos-arm64.pkg", "expanded"
          native_binary = "expanded/vitte-component.pkg/Payload/usr/local/libexec/vitte/vitte"
        else
          native_binary = "libexec/vitte/vitte"
        end
        (buildpath/"build/bin").install native_binary => "vitte"
      end
    else
      system "make", "MODE=release", "CC=#{ENV.cc}", "all"
    end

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

    # Install the upstream editor resources into Homebrew's shared directories.
    (share/"vim/vimfiles").install Dir["editors/vim/*"]
    (share/"emacs/site-lisp/vitte").install "editors/emacs/vitte-mode.el",
                                             "editors/emacs/vitte-indent.el"
    (share/"emacs/site-lisp/vitte/snippets").install "editors/emacs/snippets/vitte-mode"
    (share/"emacs/site-lisp/site-start.d/vitte-init.el").write <<~EOS
      (add-to-list 'load-path "#{opt_share}/emacs/site-lisp/vitte")
      (autoload 'vitte-mode "vitte-mode" "Major mode for Vitte." t)
      (add-to-list 'auto-mode-alist '("\\\\.\\\\(?:vit\\\\|vitte\\\\|vitl\\\\)\\\\'" . vitte-mode))
    EOS
    (share/"nano").install "editors/nano/vitte.nanorc"
    (share/"geany/filedefs").install "editors/geany/filetypes.vitte.conf" => "filetypes.Vitte.conf"
    (share/"geany/filedefs").install "editors/geany/snippets.vitte.conf"
  end

  def caveats
    <<~EOS
      To enable Nano highlighting, add to ~/.nanorc:
        include "#{opt_share}/nano/vitte.nanorc"

      Geany snippets are available in:
        #{opt_share}/geany/filedefs/snippets.vitte.conf
      Merge them into your Geany snippets configuration as needed.
    EOS
  end

  test do
    assert_match "vitte #{version}", shell_output("#{bin}/vitte --version")
    assert_match "vitte #{version}", shell_output("#{bin}/vittec --version")
    system bin/"vitte-installer-doctor"
    assert_path_exists bash_completion/"vitte"
    assert_path_exists zsh_completion/"_vitte"
    assert_path_exists fish_completion/"vitte.fish"
    assert_path_exists share/"vim/vimfiles/syntax/vitte.vim"
    assert_path_exists share/"emacs/site-lisp/vitte/vitte-indent.el"
    assert_path_exists share/"nano/vitte.nanorc"
    assert_path_exists share/"geany/filedefs/filetypes.Vitte.conf"
  end
end
