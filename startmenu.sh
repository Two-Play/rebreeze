#!/usr/bin/env bash
# Turn the ReBreeze start menu on or off.
#
#   ./startmenu.sh enable    replace the KDE launcher(s) in the panel with the ReBreeze start menu
#   ./startmenu.sh disable   back to the KDE launcher (Kickoff)
#
# Only the plugin name of the existing widget is swapped: its position in the
# panel and its icon are kept. Plasma is restarted briefly for this.
set -euo pipefail
cd "$(dirname "$(readlink -f "$0")")"

CONF="${XDG_CONFIG_HOME:-$HOME/.config}/plasma-org.kde.plasma.desktop-appletsrc"
OURS="org.kde.rebreeze.startmenu"

case "${1:-}" in
    enable)  FROM="org.kde.plasma.kickoff|org.kde.plasma.kicker|org.kde.plasma.kickerdash"; TO="$OURS" ;;
    disable) FROM="$OURS"; TO="org.kde.plasma.kickoff" ;;
    *) sed -n '2,8p' "$0"; exit 1 ;;
esac

if [[ "$1" == enable ]]; then
    kpackagetool6 --type Plasma/Applet --upgrade "plasmoid/$OURS" >/dev/null 2>&1 \
        || kpackagetool6 --type Plasma/Applet --install "plasmoid/$OURS" >/dev/null
    # German UI texts, installed per user (English is the source language)
    LOCALE_DIR="${XDG_DATA_HOME:-$HOME/.local/share}/locale/de/LC_MESSAGES"
    if command -v msgfmt >/dev/null 2>&1; then
        mkdir -p "$LOCALE_DIR"
        msgfmt -o "$LOCALE_DIR/plasma_applet_$OURS.mo" "translations/de/LC_MESSAGES/plasma_applet_$OURS.po"
    else
        echo "  Note: msgfmt (gettext) is missing – the start menu stays in English."
    fi
fi

if ! grep -qE "^plugin=($FROM)\$" "$CONF"; then
    echo "No matching launcher found in the panel – nothing to do."
    exit 0
fi

cp -a "$CONF" "$CONF.rebreeze-startmenu.bak"
# whatever happens from here on, the panel comes back
restart_plasma() {
    systemctl --user start plasma-plasmashell.service 2>/dev/null || (kstart plasmashell >/dev/null 2>&1 &)
}
trap restart_plasma EXIT
kquitapp6 plasmashell >/dev/null 2>&1 || true
# wait until it is gone (it writes its configuration while quitting)
for _ in $(seq 20); do pgrep -x plasmashell >/dev/null || break; sleep 0.5; done
sed -i -E "s/^plugin=($FROM)\$/plugin=$TO/" "$CONF"

echo "• Start menu switched to: $TO"
echo "  (previous panel configuration: $CONF.rebreeze-startmenu.bak)"
