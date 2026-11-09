#!/usr/bin/env python3
"""Add installed editor/shell integrations and an installer to local archives."""
import hashlib
import os
from pathlib import Path
import shutil
import subprocess
import tarfile
import tempfile

ROOT = Path(__file__).resolve().parent.parent
INSTALLER = r'''#!/bin/sh
set -eu
root=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
prefix=${PREFIX:-/usr/local}
case "$prefix" in /*) ;; *) echo 'PREFIX must be absolute' >&2; exit 2 ;; esac
mkdir -p "$prefix"
prefix=$(CDPATH= cd -- "$prefix" && pwd)
if [ "$root" != "$prefix" ]; then
  for directory in bin libexec share; do
    mkdir -p "$prefix/$directory"
    cp -R "$root/$directory/." "$prefix/$directory/"
  done
fi
# Stage integration registration to keep changes within the chosen prefix.
stage=$(mktemp -d)
trap 'rm -rf "$stage"' EXIT HUP INT TERM
mkdir -p "$stage$prefix/share"
ln -s "$prefix/share/vitte" "$stage$prefix/share/vitte"
DESTDIR="$stage" PREFIX="$prefix" sh "$prefix/share/vitte/tools/install-unix-integrations.sh"
rm "$stage$prefix/share/vitte"
cp -R "$stage$prefix/share/." "$prefix/share/"
printf 'Installed Vitte in %s\n' "$prefix"
printf 'Add %s/bin to PATH. Restart your shell to load completions.\n' "$prefix"
printf 'Nano: add include "%s/share/nano/vitte.nanorc" to ~/.nanorc.\n' "$prefix"
printf 'Custom prefixes may require shell and editor search-path configuration.\n'
'''

for name, directory in [
    ('vitte-0.1.1-macos-arm64.tar.gz', ''),
    ('vitte-0.1.1-portable-linux-amd64.tar.gz', 'vitte-0.1.1-portable-linux-amd64'),
]:
    archive = ROOT / name
    with tempfile.TemporaryDirectory() as temporary:
        stage = Path(temporary)
        with tarfile.open(archive) as source:
            source.extractall(stage, filter='data')
        payload = stage / directory
        (payload / 'usr/local/share').mkdir(parents=True)
        (payload / 'usr/local/share/vitte').symlink_to(payload / 'share/vitte', target_is_directory=True)
        subprocess.run([
            'sh', str(payload / 'share/vitte/tools/install-unix-integrations.sh')
        ], env={**os.environ, 'DESTDIR': str(payload), 'PREFIX': '/usr/local'}, check=True)
        (payload / 'usr/local/share/vitte').unlink()
        shutil.copytree(payload / 'usr/local/share', payload / 'share', dirs_exist_ok=True)
        shutil.rmtree(payload / 'usr')
        # Include companion files needed by the editor modes.
        for editor, destination in [('vim', 'vim/vimfiles'), ('emacs', 'emacs/site-lisp')]:
            shutil.copytree(payload / 'share/vitte/editors' / editor,
                            payload / 'share' / destination, dirs_exist_ok=True)
        installer = payload / 'install.sh'
        installer.write_text(INSTALLER)
        installer.chmod(0o755)
        (payload / 'INSTALL.txt').write_text(
            'Install compiler, editor support and Bash/Zsh/Fish completions:\n\n'
            '    sudo sh ./install.sh\n\n'
            'Custom prefix (no sudo for a user-owned directory):\n\n'
            '    PREFIX="$HOME/.local" sh ./install.sh\n\n'
            'Editor support: Vim, Emacs, Nano and Geany.\n'
            'For custom prefixes, configure editor runtime/load paths and shell\n'
            'completion search paths. Nano: include "PREFIX/share/nano/vitte.nanorc"\n'
            'in ~/.nanorc. Geany snippets are supplied as snippets.vitte.conf;\n'
            'merge them into your Geany snippets configuration if desired.\n'
        )
        output = stage / 'repacked.tar.gz'
        with tarfile.open(output, 'w:gz') as target:
            if directory:
                target.add(payload, arcname=directory)
            else:
                for entry in sorted(payload.iterdir()):
                    if entry != output:
                        target.add(entry, arcname=entry.name)
        shutil.copyfile(output, archive)
    digest = hashlib.sha256(archive.read_bytes()).hexdigest()
    Path(str(archive) + '.sha256').write_text(f'{digest}  {name}\n')
