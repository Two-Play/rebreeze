#!/usr/bin/env bash
# Tray aufräumen wie bei Windows 11 oder zurücksetzen.
#
#   ./tray.sh group   nur Netzwerk, Lautstärke, Akku und Benachrichtigungen fest
#                     im Panel; Zwischenablage, KDE Connect, Bluetooth & Co. ins
#                     ^-Menü. Apps (Discord, Steam …) und Widgets wie Medien,
#                     Geräte oder Drucker erscheinen weiterhin, solange sie aktiv sind.
#   ./tray.sh reset   KDE-Standard (Plasma entscheidet nach Status)
#
# Elemente, die Aufmerksamkeit brauchen, zeigt Plasma immer an.
set -euo pipefail

SHOWN='["org.kde.plasma.networkmanagement","org.kde.plasma.volume","org.kde.plasma.battery","org.kde.plasma.notifications"]'
HIDDEN='["org.kde.plasma.clipboard","org.kde.kdeconnect","org.kde.plasma.bluetooth","org.kde.kscreen","org.kde.plasma.brightness","org.kde.plasma.keyboardlayout","org.kde.plasma.manage-inputmethod","org.kde.plasma.dwellclicker","org.kde.plasma.vault"]'

case "${1:-}" in
    group) S="$SHOWN"; H="$HIDDEN" ;;
    reset) S='[]'; H='[]' ;;
    *) sed -n '2,11p' "$0"; exit 1 ;;
esac

script="panels().forEach(function (p) {
  p.widgets('org.kde.plasma.systemtray').forEach(function (t) {
    t.currentConfigGroup = ['General'];
    t.writeConfig('shownItems', $S);
    t.writeConfig('hiddenItems', $H);
    t.reloadConfig();
  });
});"
dbus-send --session --print-reply --type=method_call --dest=org.kde.plasmashell /PlasmaShell \
    org.kde.PlasmaShell.evaluateScript "string:$script" >/dev/null
echo "• Tray: $1"
