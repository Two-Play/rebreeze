#!/usr/bin/env bash
# Anthrazit-Taskleiste ein- oder ausschalten.
#
#   ./taskbar.sh enable    KDE-Taskleiste(n) im Panel durch die Anthrazit-Taskleiste ersetzen
#   ./taskbar.sh disable   zurück zur KDE-Taskleiste (nur Symbole)
#
# Getauscht wird nur der Plugin-Name des vorhandenen Widgets. Position im Panel
# und angeheftete Apps (Schlüssel "launchers") bleiben dabei erhalten.
# Plasma wird dafür kurz neu gestartet.
set -euo pipefail
cd "$(dirname "$(readlink -f "$0")")"

CONF="${XDG_CONFIG_HOME:-$HOME/.config}/plasma-org.kde.plasma.desktop-appletsrc"
OURS="org.kde.anthrazit.tasks"

case "${1:-}" in
    enable)  FROM="org.kde.plasma.icontasks|org.kde.plasma.taskmanager"; TO="$OURS" ;;
    disable) FROM="$OURS"; TO="org.kde.plasma.icontasks" ;;
    *) sed -n '2,8p' "$0"; exit 1 ;;
esac

if [[ "$1" == enable ]]; then
    kpackagetool6 --type Plasma/Applet --upgrade "plasmoid/$OURS" >/dev/null 2>&1 \
        || kpackagetool6 --type Plasma/Applet --install "plasmoid/$OURS" >/dev/null
    # Fortschritt, Zähler und Sprunglisten kommen aus KDEs eigener Taskleisten-
    # Bibliothek: eine Verknüpfung darauf macht sie für unser Widget ladbar.
    # Fehlt sie, läuft die Taskleiste ohne diese Extras.
    PLUGINS=$(qtpaths6 --query QT_INSTALL_PLUGINS 2>/dev/null || echo /usr/lib64/qt6/plugins)
    KDE_TM="$PLUGINS/plasma/applets/org.kde.plasma.taskmanager.so"
    SHIM="${XDG_DATA_HOME:-$HOME/.local/share}/plasma/plasmoids/$OURS/contents/ui/kdetasks"
    if [[ -f "$KDE_TM" ]]; then
        ln -sf "$KDE_TM" "$SHIM/libanthrazittm.so"
    else
        echo "  Hinweis: $KDE_TM fehlt – Fortschritt, Zähler und Sprunglisten sind aus."
    fi
fi

if ! grep -qE "^plugin=($FROM)\$" "$CONF"; then
    echo "Keine passende Taskleiste im Panel gefunden – nichts zu tun."
    exit 0
fi

cp -a "$CONF" "$CONF.anthrazit-taskbar.bak"
kquitapp6 plasmashell >/dev/null 2>&1 || true
sleep 1
sed -i -E "s/^plugin=($FROM)\$/plugin=$TO/" "$CONF"
# über den Dienst starten, damit dessen Umgebung (eigene Lautstärkeanzeige) gilt
systemctl --user start plasma-plasmashell.service 2>/dev/null || (kstart plasmashell >/dev/null 2>&1 &)

echo "• Taskleiste umgestellt auf: $TO"
echo "  (vorherige Panel-Konfiguration: $CONF.anthrazit-taskbar.bak)"
