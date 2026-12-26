#!/usr/bin/env bash
# Tidy the tray, or reset it.
#
#   ./tray.sh quick   compact layout: network, volume and battery become one
#                     button with quick settings (ReBreeze Quick Settings, next to
#                     the tray); the clock shows the date below the time; all other
#                     tray items go into the ^ menu, only notifications stay.
#   ./tray.sh group   only network, volume, battery and notifications fixed
#                     in the panel; clipboard, KDE Connect, Bluetooth & Co. go into the
#                     ^ menu. Apps (Discord, Steam …) and widgets such as media,
#                     devices or printers still appear as long as they are active.
#   ./tray.sh reset   KDE default (Plasma decides based on status), without the
#                     quick settings button
#
# Items that need attention are always shown by Plasma. Hidden widgets keep
# working: volume and brightness keys, battery warnings.
set -euo pipefail
cd "$(dirname "$(readlink -f "$0")")"

QUICK="org.kde.rebreeze.quicksettings"
SHOWN='["org.kde.plasma.networkmanagement","org.kde.plasma.volume","org.kde.plasma.battery","org.kde.plasma.notifications","rebreeze-notifications"]'
HIDDEN='"org.kde.plasma.clipboard","org.kde.kdeconnect","org.kde.plasma.bluetooth","org.kde.kscreen","org.kde.plasma.brightness","org.kde.plasma.keyboardlayout","org.kde.plasma.manage-inputmethod","org.kde.plasma.dwellclicker","org.kde.plasma.vault"'
# in the quick settings: network, volume, battery, media
COVERED='"org.kde.plasma.networkmanagement","org.kde.plasma.volume","org.kde.plasma.battery","org.kde.plasma.mediacontroller"'

# a copy of the panel configuration before the first change
backup_panel() {
    local conf="${XDG_CONFIG_HOME:-$HOME/.config}/plasma-org.kde.plasma.desktop-appletsrc"
    [ -f "$conf" ] && cp -a "$conf" "$conf.rebreeze-tray.bak"
    return 0
}

plasma_script() {
    dbus-send --session --print-reply --type=method_call --dest=org.kde.plasmashell /PlasmaShell \
        org.kde.PlasmaShell.evaluateScript "string:$1" >/dev/null
}

tray_items() {
    plasma_script "panels().forEach(function (p) {
      p.widgets('org.kde.plasma.systemtray').forEach(function (t) {
        t.currentConfigGroup = ['General'];
        t.writeConfig('shownItems', $1);
        t.writeConfig('hiddenItems', $2);
        t.reloadConfig();
      });
    });"
}

install_quick() {
    kpackagetool6 --type Plasma/Applet --upgrade "plasmoid/$QUICK" >/dev/null 2>&1 \
        || kpackagetool6 --type Plasma/Applet --install "plasmoid/$QUICK" >/dev/null
    local locale_dir="${XDG_DATA_HOME:-$HOME/.local/share}/locale/de/LC_MESSAGES"
    if command -v msgfmt >/dev/null 2>&1; then
        mkdir -p "$locale_dir"
        msgfmt -o "$locale_dir/plasma_applet_$QUICK.mo" "translations/de/LC_MESSAGES/plasma_applet_$QUICK.po"
    else
        echo "  Note: msgfmt (gettext) is missing – the quick settings stay in English."
    fi
}

# Put the quick settings right after the tray. The panel keeps the order in
# memory and writes it back when it quits, so this happens while Plasma is stopped.
place_quick() {
    local conf="${XDG_CONFIG_HOME:-$HOME/.config}/plasma-org.kde.plasma.desktop-appletsrc"
    # the backup was made before the first change (backup_panel); a missing
    # configuration is found before the panel is stopped
    [ -f "$conf" ] || { echo "No panel configuration found: $conf" >&2; return 1; }
    trap 'systemctl --user start plasma-plasmashell.service 2>/dev/null || (kstart plasmashell >/dev/null 2>&1 &)' EXIT
    systemctl --user stop plasma-plasmashell.service 2>/dev/null || kquitapp6 plasmashell >/dev/null 2>&1 || true
    for _ in $(seq 20); do pgrep -x plasmashell >/dev/null || break; sleep 0.5; done
    python3 - "$conf" "$QUICK" <<'PY'
import re, sys
path, quick = sys.argv[1], sys.argv[2]
lines = open(path).read().split("\n")
# which plugin each applet is: [Containments][c][Applets][a] ... plugin=
plugins, group = {}, None
for line in lines:
    m = re.fullmatch(r"\[Containments\]\[(\d+)\]\[Applets\]\[(\d+)\]", line)
    if line.startswith("["):
        group = (m.group(1), m.group(2)) if m else None
    elif group and line.startswith("plugin="):
        plugins[group] = line[len("plugin="):]
cont = None
for i, line in enumerate(lines):
    if line.startswith("["):
        m = re.fullmatch(r"\[Containments\]\[(\d+)\]\[General\]", line)
        cont = m.group(1) if m else None
    elif cont and line.startswith("AppletOrder="):
        order = line[len("AppletOrder="):].split(";")
        tray = [a for a in order if plugins.get((cont, a)) == "org.kde.plasma.systemtray"]
        mine = [a for a in order if plugins.get((cont, a)) == quick]
        if tray and mine:
            order = [a for a in order if a not in mine]
            k = order.index(tray[0]) + 1
            lines[i] = "AppletOrder=" + ";".join(order[:k] + mine + order[k:])
open(path, "w").write("\n".join(lines))
PY
    systemctl --user start plasma-plasmashell.service 2>/dev/null || (kstart plasmashell >/dev/null 2>&1 &)
}

case "${1:-}" in
    quick)
        backup_panel
        install_quick
        tray_items '["org.kde.plasma.notifications","rebreeze-notifications"]' "[$COVERED,$HIDDEN]"
        # button right of the tray, date below the time
        plasma_script "panels().forEach(function (p) {
          var trays = p.widgets('org.kde.plasma.systemtray');
          if (!trays.length) return;
          var mine = p.widgets('$QUICK');
          if (!mine.length) p.addWidget('$QUICK');
          p.widgets('org.kde.plasma.digitalclock').forEach(function (c) {
            c.currentConfigGroup = ['Appearance'];
            c.writeConfig('showDate', true);
            c.writeConfig('dateDisplayFormat', 'BelowTime');
            c.writeConfig('dateFormat', 'shortDate');
            c.reloadConfig();
          });
        });"
        place_quick
        ;;
    group)
        backup_panel
        tray_items "$SHOWN" "[$HIDDEN]"
        ;;
    reset)
        backup_panel
        tray_items '[]' '[]'
        plasma_script "panels().forEach(function (p) {
          p.widgets('$QUICK').forEach(function (w) { w.remove(); });
        });"
        ;;
    *) sed -n '2,17p' "$0"; exit 1 ;;
esac
echo "• Tray: $1"
