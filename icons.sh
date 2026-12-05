#!/usr/bin/env bash
# ReBreeze Fluent – own icons for the system and the KDE apps.
#
#   ./icons.sh install              install for the current user and activate
#   ./icons.sh install --folders Petrol
#                                   folder color: Platin | Petrol | Bernstein |
#                                   Eisblau | Gelb (default: the accent of the
#                                   active ReBreeze color scheme, otherwise Gelb)
#   ./icons.sh files                only copy the files, activate nothing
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

install_files() {
    if [[ -z "$FOLDERS" ]]; then
        scheme=$(kreadconfig6 --file kdeglobals --group General --key ColorScheme 2>/dev/null || true)
        case "$scheme" in
            ReBreezePlatin|ReBreezePetrol|ReBreezeBernstein|ReBreezeEisblau) FOLDERS="${scheme#ReBreeze}" ;;
            *) FOLDERS="Gelb" ;;
        esac
    fi
    case "$FOLDERS" in
        Platin|Petrol|Bernstein|Eisblau|Gelb) ;;
        *) echo "Unknown folder color '$FOLDERS'. Valid: Platin, Petrol, Bernstein, Eisblau, Gelb" >&2; exit 1 ;;
    esac
    mkdir -p "$DATA/icons"
    if command -v python3 >/dev/null; then
        python3 tools/gen-icon-theme.py --folders "$FOLDERS" --out "$TARGET" >/dev/null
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
        echo "Apps that are already open show the new icons after a restart."
        ;;
    files)
        install_files
        ;;
    uninstall)
        prev=$(cat "$PREVIOUS" 2>/dev/null || echo breeze-dark)
        [[ "$prev" == "$THEME" || ! -d "$DATA/icons/$prev" && ! -d "/usr/share/icons/$prev" ]] && prev="breeze-dark"
        if [[ "$(kreadconfig6 --file kdeglobals --group Icons --key Theme 2>/dev/null)" == "$THEME" ]]; then
            apply_theme "$prev"
            echo "• Icon theme \"$prev\" active again"
        fi
        rm -rf "$TARGET"
        rm -f "$PREVIOUS"
        echo "• Icon theme \"ReBreeze Fluent\" removed"
        ;;
    *) sed -n '2,13p' "$0"; exit 1 ;;
esac
