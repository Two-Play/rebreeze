#!/usr/bin/env bash
# Tidy the tray like Windows 11, or reset it.
#
#   ./tray.sh group   only network, volume, battery and notifications fixed
#                     in the panel; clipboard, KDE Connect, Bluetooth & Co. go into the
#                     ^ menu. Apps (Discord, Steam …) and widgets such as media,
#                     devices or printers still appear as long as they are active.
#   ./tray.sh reset   KDE default (Plasma decides based on status)
#
# Items that need attention are always shown by Plasma.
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
