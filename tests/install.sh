#!/bin/sh
set -eu
cd "$(dirname "$0")/.."
sandbox=$(mktemp -d)
trap 'rm -rf -- "$sandbox"' EXIT
export HOME="$sandbox/home" XDG_CONFIG_HOME="$sandbox/config folder" XDG_DATA_HOME="$sandbox/data"
export PATH="$sandbox:$PATH"
printf '#!/bin/sh\nexit 1\n' > "$sandbox/qs"
chmod +x "$sandbox/qs"
dest="$XDG_CONFIG_HOME/quickshell/desktop-todo"
mkdir -p "$XDG_DATA_HOME/desktop-todo"
data="$XDG_DATA_HOME/desktop-todo/tasks.json"
printf 'unchanged' > "$data"
sh install.sh
sh install.sh
for file in SyncController.qml SyncSettings.qml todoist_sync.py CompletedBar.qml Composer.qml Noctalia.qml Preferences.qml QuickCapture.qml Schedule.qml Glyph.qml IconAction.qml TextAction.qml TaskList.qml TaskRow.qml TodoCard.qml shell.qml; do
    cmp "desktop_todo/qml/$file" "$dest/$file"
done
touch "$dest/my-own-file"
sh install.sh uninstall
test ! -e "$dest/shell.qml"
test -f "$dest/my-own-file"
if sh install.sh; then exit 1; fi
if sh install.sh uninstall; then exit 1; fi
test "$(cat "$data")" = unchanged
echo "Install, update, uninstall and data protection passed."
