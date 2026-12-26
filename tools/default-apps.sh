#!/usr/bin/env bash
# Makes installed ReBreeze apps the default apps of the current user.
#
#   tools/default-apps.sh imageviewer mediaplayer files terminal
#
#   imageviewer   pictures open in Photos
#   mediaplayer   music and videos open in the media player
#   files         folders open in Files
#   terminal      "Open terminal here" and the like start the ReBreeze terminal
#
# Only apps whose launcher is installed in ~/.local are taken. The file
# types come from the launcher's MimeType line; inode/directory (folders)
# only for Files, even where another launcher lists it too.
# Undo: Settings › Apps › Default apps, or System Settings.
set -euo pipefail

APPS="${XDG_DATA_HOME:-$HOME/.local/share}/applications"

for app in "$@"; do
    desktop="org.kde.rebreeze.$app.desktop"
    if [[ ! -f "$APPS/$desktop" ]]; then
        echo "• $app is not installed – not made the default"
        continue
    fi
    if [[ "$app" == terminal ]]; then
        exec_line=$(sed -n 's/^Exec=//p' "$APPS/$desktop" | head -1)
        kwriteconfig6 --file kdeglobals --group General --key TerminalApplication "${exec_line%% %*}"
        kwriteconfig6 --file kdeglobals --group General --key TerminalService "$desktop"
        echo "• Default terminal: ReBreeze Terminal"
        continue
    fi
    types=$(sed -n 's/^MimeType=//p' "$APPS/$desktop" | head -1 | tr ';' '\n' | grep -v '^$' || true)
    [[ "$app" != files ]] && types=$(grep -vx 'inode/directory' <<<"$types" || true)
    if [[ -z "$types" ]]; then
        echo "• $app opens no file types – nothing to do"
        continue
    fi
    # as KDE's own "Default applications" writes it: the default, and the
    # app first among the ones offered for the type
    while IFS= read -r type; do
        kwriteconfig6 --file mimeapps.list --group "Default Applications" --key "$type" "$desktop"
        added=$(kreadconfig6 --file mimeapps.list --group "Added Associations" --key "$type")
        rest=$(tr ';' '\n' <<<"$added" | grep -vx -e '' -e "$desktop" | tr '\n' ';' || true)
        kwriteconfig6 --file mimeapps.list --group "Added Associations" --key "$type" "$desktop;$rest"
    done <<<"$types"
    echo "• Default for $(wc -l <<<"$types") file types: $desktop"
done
kbuildsycoca6 >/dev/null 2>&1 || true
