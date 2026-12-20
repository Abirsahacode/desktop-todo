#!/bin/sh
# User-local Quickshell installation. Task data lives outside this directory.
set -eu
umask 077
dest=${XDG_CONFIG_HOME:-"$HOME/.config"}/quickshell/desktop-todo
src=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)/desktop_todo/qml
files="SyncController.qml SyncSettings.qml todoist_sync.py CompletedBar.qml Composer.qml Noctalia.qml Preferences.qml QuickCapture.qml Schedule.qml Glyph.qml IconAction.qml TextAction.qml TaskRow.qml TaskList.qml TodoCard.qml shell.qml"
marker=.desktop-todo-install

die() { printf '%s\n' "$*" >&2; exit 1; }
case "$dest" in /*) ;; *) die "Please use an absolute config path." ;; esac
[ ! -L "$dest" ] || die "Refusing to change a symlink at $dest."
case "${1:-install}" in
    install)
        command -v qs >/dev/null || die "Install Quickshell first. The window app does not require it."
        for f in $files; do
            [ -f "$src/$f" ] || die "Missing file $src/$f"
        done
        if [ -e "$dest" ]; then
            [ -f "$dest/$marker" ] || die "Existing configuration at $dest. Move it aside first."
            for f in $files; do
                [ ! -L "$dest/$f" ] && [ ! -d "$dest/$f" ] || die "Unexpected entry at $dest/$f"
            done
        else
            mkdir -p "$dest"
            touch "$dest/$marker"
        fi
        for f in $files; do
            install -m 600 "$src/$f" "$dest/$f"
        done
        printf 'Installed in %s\nStart with  qs -n -c desktop-todo\n' "$dest"
        ;;
    uninstall)
        [ -f "$dest/$marker" ] || die "No managed installation at $dest."
        for f in $files "$marker"; do
            rm -f -- "$dest/$f"
        done
        rmdir "$dest" 2>/dev/null || printf 'Other files remain in %s\n' "$dest"
        printf 'Widget removed. Saved tasks kept.\n'
        ;;
    *) die "Usage  sh install.sh [install|uninstall]" ;;
esac
