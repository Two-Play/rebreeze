#!/usr/bin/env bash
# Turn the ReBreeze taskbar on or off.
#
#   ./taskbar.sh enable    replace the KDE taskbar(s) in the panel with the ReBreeze taskbar
#   ./taskbar.sh disable   back to the KDE taskbar (icons only)
#
# Only the plugin name of the existing widget is swapped. Its position in the panel
# and the pinned apps (key "launchers") are kept.
# Plasma is restarted briefly for this.
set -euo pipefail
cd "$(dirname "$(readlink -f "$0")")"

CONF="${XDG_CONFIG_HOME:-$HOME/.config}/plasma-org.kde.plasma.desktop-appletsrc"
OURS="org.kde.rebreeze.tasks"

case "${1:-}" in
    enable)  FROM="org.kde.plasma.icontasks|org.kde.plasma.taskmanager"; TO="$OURS" ;;
    disable) FROM="$OURS"; TO="org.kde.plasma.icontasks" ;;
    *) sed -n '2,8p' "$0"; exit 1 ;;
esac

if [[ "$1" == enable ]]; then
    kpackagetool6 --type Plasma/Applet --upgrade "plasmoid/$OURS" >/dev/null 2>&1 \
        || kpackagetool6 --type Plasma/Applet --install "plasmoid/$OURS" >/dev/null
    # Progress, counters and jump lists come from KDE's own taskbar library:
    # a symlink to it makes them loadable for our widget.
    # If it is missing, the taskbar runs without these extras.
    PLUGINS=$(qtpaths6 --query QT_INSTALL_PLUGINS 2>/dev/null || echo /usr/lib64/qt6/plugins)
    KDE_TM="$PLUGINS/plasma/applets/org.kde.plasma.taskmanager.so"
    SHIM="${XDG_DATA_HOME:-$HOME/.local/share}/plasma/plasmoids/$OURS/contents/ui/kdetasks"
    if [[ -f "$KDE_TM" ]]; then
        ln -sf "$KDE_TM" "$SHIM/librebreezetm.so"
    else
        echo "  Note: $KDE_TM is missing – progress, counters and jump lists are off."
    fi
    # German UI texts: English is the source language, German comes from this catalog.
    # Installed per user, so KDE picks it up for German locales only.
    LOCALE_DIR="${XDG_DATA_HOME:-$HOME/.local/share}/locale/de/LC_MESSAGES"
    if command -v msgfmt >/dev/null 2>&1; then
        mkdir -p "$LOCALE_DIR"
        msgfmt -o "$LOCALE_DIR/plasma_applet_$OURS.mo" "translations/de/LC_MESSAGES/plasma_applet_$OURS.po"
    else
        echo "  Note: msgfmt (gettext) is missing – the taskbar stays in English."
    fi
fi

if ! grep -qE "^plugin=($FROM)\$" "$CONF"; then
    echo "No matching taskbar found in the panel – nothing to do."
    exit 0
fi

cp -a "$CONF" "$CONF.rebreeze-taskbar.bak"
kquitapp6 plasmashell >/dev/null 2>&1 || true
sleep 1
sed -i -E "s/^plugin=($FROM)\$/plugin=$TO/" "$CONF"
# Start via the service so its environment (custom volume display) applies
systemctl --user start plasma-plasmashell.service 2>/dev/null || (kstart plasmashell >/dev/null 2>&1 &)

echo "• Taskbar switched to: $TO"
echo "  (previous panel configuration: $CONF.rebreeze-taskbar.bak)"
