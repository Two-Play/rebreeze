#!/usr/bin/env bash
# ReBreeze Fluent – own icons for the system and the KDE apps.
#
#   ./icons.sh install              install for the current user and activate
#   ./icons.sh install --folders Petrol
#                                   folder color: Akzent | Platin | Petrol |
#                                   Bernstein | Eisblau | Gelb | #rrggbb
#                                   (default: Akzent, the accent colour of the
#                                   colour scheme; the folders follow it when it
#                                   changes)
#   ./icons.sh files                only copy the files, activate nothing
#   ./icons.sh follow               folders in the accent colour again, if it
#                                   changed (run by a systemd path unit)
#   ./icons.sh uninstall            back to the icon theme used before
#
# Only icons of the system (actions, folders, drives, file types, status) and
# of KDE apps are replaced. Every other app keeps its own icon: the theme
# inherits from Breeze Dark, Breeze and hicolor.
set -euo pipefail
cd "$(dirname "$(readlink -f "$0")")"

DATA="${XDG_DATA_HOME:-$HOME/.local/share}"
CACHE="${XDG_CACHE_HOME:-$HOME/.cache}"
THEME="ReBreezeFluent"
TARGET="$DATA/icons/$THEME"
PREVIOUS="$DATA/rebreeze/icons-previous"
# the folder colour chosen at install, and the accent the folders were made in
CHOSEN="$DATA/rebreeze/icons-folders"
MADE="$DATA/rebreeze/icons-accent"
# a copy of this script and the generator: the unit that follows the accent
# colour must keep working when this folder is moved or gone
TOOL="$DATA/rebreeze/icons-tool"
UNITS="${XDG_CONFIG_HOME:-$HOME/.config}/systemd/user"
ACTION="${1:-}"
shift || true

FOLDERS=""
while [[ $# -gt 0 ]]; do
    case "$1" in
        --folders) FOLDERS="${2:?Folder color missing}"; shift 2 ;;
        *) echo "Unknown option: $1" >&2; exit 1 ;;
    esac
done

apply_theme() {
    # plasma-changeicons also tells running apps; kwriteconfig6 is the fallback
    /usr/libexec/plasma-changeicons "$1" >/dev/null 2>&1 \
        || kwriteconfig6 --file kdeglobals --group Icons --key Theme "$1"
    # KIconLoader keeps found paths in a shared cache
    rm -f "$CACHE"/icon-cache.kcache
}

# the accent colour of the colour scheme as #rrggbb (what the apps use:
# DecorationFocus), an own accent colour wins
accent_hex() {
    local rgb
    rgb=$(kreadconfig6 --file kdeglobals --group General --key AccentColor 2>/dev/null || true)
    [[ -z "$rgb" ]] && rgb=$(kreadconfig6 --file kdeglobals --group Colors:View --key DecorationFocus 2>/dev/null || true)
    if [[ "$rgb" =~ ^([0-9]+),([0-9]+),([0-9]+) ]]; then
        printf '#%02x%02x%02x\n' "${BASH_REMATCH[1]}" "${BASH_REMATCH[2]}" "${BASH_REMATCH[3]}"
    else
        echo "#f4bd3c"
    fi
}

install_files() {
    [[ -z "$FOLDERS" ]] && FOLDERS="$(cat "$CHOSEN" 2>/dev/null || echo Akzent)"
    if [[ ! "$FOLDERS" =~ ^(Akzent|Platin|Petrol|Bernstein|Eisblau|Gelb|#[0-9a-fA-F]{6})$ ]]; then
        echo "Unknown folder color '$FOLDERS'. Valid: Akzent, Platin, Petrol, Bernstein, Eisblau, Gelb or #rrggbb" >&2
        exit 1
    fi
    mkdir -p "$(dirname "$CHOSEN")"
    echo "$FOLDERS" > "$CHOSEN"
    local color="$FOLDERS"
    if [[ "$FOLDERS" == Akzent ]]; then
        color=$(accent_hex)
        echo "$color" > "$MADE"
    fi
    mkdir -p "$DATA/icons"
    if command -v python3 >/dev/null; then
        python3 tools/gen-icon-theme.py --folders "$color" --out "$TARGET" >/dev/null
    else
        # without Python: the prepared copy (yellow folders)
        rm -rf "$TARGET"
        cp -a "icons/$THEME" "$TARGET"
        FOLDERS="Gelb"
    fi
    echo "• Icon theme \"ReBreeze Fluent\" installed: $TARGET (folders: $FOLDERS)"
}

case "$ACTION" in
    install)
        install_files
        current=$(kreadconfig6 --file kdeglobals --group Icons --key Theme 2>/dev/null || true)
        if [[ "$current" != "$THEME" ]]; then
            mkdir -p "$(dirname "$PREVIOUS")"
            echo "${current:-breeze-dark}" > "$PREVIOUS"
        fi
        apply_theme "$THEME"
        echo "• Icon theme activated (previous: $(cat "$PREVIOUS" 2>/dev/null || echo breeze-dark))"
        # the folders follow the accent colour: a path unit watches kdeglobals
        mkdir -p "$UNITS" "$TOOL/tools"
        if [[ "$PWD" != "$(readlink -f "$TOOL")" ]]; then
            cp icons.sh "$TOOL/"
            cp tools/gen-icon-theme.py "$TOOL/tools/"
        fi
        printf '%s\n' "[Unit]" "Description=ReBreeze Fluent: folders in the accent colour" "" \
            "[Service]" "Type=oneshot" "ExecStart=\"$TOOL/icons.sh\" follow" > "$UNITS/rebreeze-icon-accent.service"
        printf '%s\n' "[Unit]" "Description=ReBreeze Fluent: watch the accent colour" "" \
            "[Path]" "PathChanged=%h/.config/kdeglobals" "" "[Install]" "WantedBy=default.target" > "$UNITS/rebreeze-icon-accent.path"
        systemctl --user daemon-reload 2>/dev/null || true
        systemctl --user enable --now rebreeze-icon-accent.path >/dev/null 2>&1 || true
        echo "• Folders follow the accent colour"
        echo "Apps that are already open show the new icons after a restart."
        ;;
    files)
        install_files
        ;;
    follow)
        # only for the active theme with folders in the accent colour
        [[ "$(kreadconfig6 --file kdeglobals --group Icons --key Theme 2>/dev/null)" == "$THEME" ]] || exit 0
        [[ "$(cat "$CHOSEN" 2>/dev/null || echo Akzent)" == Akzent ]] || exit 0
        [[ "$(accent_hex)" == "$(cat "$MADE" 2>/dev/null)" ]] && exit 0
        FOLDERS=Akzent
        install_files >/dev/null
        # running apps load the new folders
        apply_theme "$THEME"
        ;;
    uninstall)
        prev=$(cat "$PREVIOUS" 2>/dev/null || echo breeze-dark)
        [[ "$prev" == "$THEME" || ! -d "$DATA/icons/$prev" && ! -d "/usr/share/icons/$prev" ]] && prev="breeze-dark"
        if [[ "$(kreadconfig6 --file kdeglobals --group Icons --key Theme 2>/dev/null)" == "$THEME" ]]; then
            apply_theme "$prev"
            echo "• Icon theme \"$prev\" active again"
        fi
        systemctl --user disable --now rebreeze-icon-accent.path >/dev/null 2>&1 || true
        rm -f "$UNITS/rebreeze-icon-accent.path" "$UNITS/rebreeze-icon-accent.service"
        systemctl --user daemon-reload 2>/dev/null || true
        rm -rf "$TARGET"
        rm -f "$PREVIOUS" "$CHOSEN" "$MADE" "$TOOL/icons.sh" "$TOOL/tools/gen-icon-theme.py"
        rmdir "$TOOL/tools" "$TOOL" 2>/dev/null || true
        echo "• Icon theme \"ReBreeze Fluent\" removed"
        ;;
    *) sed -n '2,13p' "$0"; exit 1 ;;
esac
