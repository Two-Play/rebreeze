#!/usr/bin/env bash
# ReBreeze – removes the theme and restores the settings from before the
# first installation.
set -euo pipefail

DATA="${XDG_DATA_HOME:-$HOME/.local/share}"
CONF="${XDG_CONFIG_HOME:-$HOME/.config}"
BACKUP="$DATA/rebreeze/backup"

if [[ -d "$BACKUP" ]]; then
    plasma-apply-lookandfeel --apply org.kde.breezedark.desktop >/dev/null 2>&1 || true
    # Restore the panel configuration only when the Plasma shell has stopped,
    # otherwise plasmashell overwrites it with its own state on exit.
    RESTART_SHELL=0
    for f in plasma-org.kde.plasma.desktop-appletsrc plasmashellrc; do
        if [[ -f "$BACKUP/$f" ]] && ! cmp -s "$BACKUP/$f" "$CONF/$f"; then RESTART_SHELL=1; fi
    done
    [[ $RESTART_SHELL -eq 1 ]] && kquitapp6 plasmashell >/dev/null 2>&1 || true
    (cd "$BACKUP" && find . -type f) | while IFS= read -r f; do
        mkdir -p "$CONF/$(dirname "$f")"
        cp -a "$BACKUP/$f" "$CONF/$f"
    done
    [[ $RESTART_SHELL -eq 1 ]] && { systemctl --user start plasma-plasmashell.service 2>/dev/null || { kstart plasmashell >/dev/null 2>&1 & disown; }; }
    echo "• Settings restored from backup"
else
    echo "• No backup found – switching to Breeze Dark"
    plasma-apply-lookandfeel --apply org.kde.breezedark.desktop
fi

kwriteconfig6 --file kwinrc --group Plugins --key rebreeze-center-launcherEnabled --delete
kpackagetool6 --type KWin/Script --remove rebreeze-center-launcher >/dev/null 2>&1 || true
dbus-send --session --type=method_call --dest=org.kde.KWin /Effects org.kde.kwin.Effects.unloadEffect string:rebreeze-osd 2>/dev/null || true
kwriteconfig6 --file kwinrc --group Plugins --key rebreeze-osdEnabled --delete
kpackagetool6 --type KWin/Effect --remove rebreeze-osd >/dev/null 2>&1 || true
dbus-send --session --type=method_call --dest=org.kde.KWin /Effects org.kde.kwin.Effects.unloadEffect string:rebreeze-menus 2>/dev/null || true
kwriteconfig6 --file kwinrc --group Plugins --key rebreeze-menusEnabled --delete
kpackagetool6 --type KWin/Effect --remove rebreeze-menus >/dev/null 2>&1 || true
rm -f "$CONF/systemd/user/plasma-plasmashell.service.d/rebreeze.conf"
rmdir "$CONF/systemd/user/plasma-plasmashell.service.d" 2>/dev/null || true
systemctl --user daemon-reload 2>/dev/null || true
# ReBreeze taskbar: the panel configuration above is restored from the backup
kpackagetool6 --type Plasma/Applet --remove org.kde.rebreeze.tasks >/dev/null 2>&1 || true
# Quick settings (./tray.sh quick): its widget goes with the restored panel configuration
kpackagetool6 --type Plasma/Applet --remove org.kde.rebreeze.quicksettings >/dev/null 2>&1 || true
rm -f "$DATA/locale/de/LC_MESSAGES/plasma_applet_org.kde.rebreeze.quicksettings.mo"
# Reset launch feedback to the KDE default if no klaunchrc existed before ReBreeze
[[ -f "$BACKUP/klaunchrc" ]] || rm -f "$CONF/klaunchrc"
# Store update watcher (./store.sh install): no longer start it with the session
pkill -f "rebreeze-store --notifier" 2>/dev/null || true
rm -f "$CONF/autostart/org.kde.rebreeze.store.notifier.desktop"
rm -f "$DATA"/color-schemes/ReBreeze*.colors
# GTK colour chooser style: our CSS file and its @import line in gtk.css (host and Flatpak apps)
bash "$(dirname "$(readlink -f "$0")")/tools/gtk-colorchooser.sh" remove || true
rm -rf "$DATA/icons/ReBreeze" "$DATA/icons/ReBreezeFluent"
rm -rf "$DATA/sounds/ReBreeze" "$DATA/sounds/ReBreezeTiefe" "$DATA/sounds/ReBreezeAura"
case "$(gsettings get org.gnome.desktop.sound theme-name 2>/dev/null)" in
    *ReBreeze*) gsettings set org.gnome.desktop.sound theme-name "$(kreadconfig6 --file kdeglobals --group Sounds --key Theme --default ocean)" 2>/dev/null || true ;;
esac
# The sound theme comes back with kdeglobals; align the GTK setting
SND=$(kreadconfig6 --file kdeglobals --group Sounds --key Theme)
for g in "$CONF/gtk-3.0/settings.ini" "$CONF/gtk-4.0/settings.ini"; do
    [[ -f "$g" ]] && sed -i "s/^gtk-sound-theme-name=ReBreeze\(Tiefe\|Aura\)\?\$/gtk-sound-theme-name=${SND:-ocean}/" "$g" || true
done
# Apply the icon theme from the restored kdeglobals right away
ICONS=$(kreadconfig6 --file kdeglobals --group Icons --key Theme)
/usr/libexec/plasma-changeicons "${ICONS:-breeze-dark}" >/dev/null 2>&1 || true
rm -rf "$DATA/plasma/desktoptheme/rebreeze" "$DATA/plasma/desktoptheme/rebreeze-square" "$DATA/plasma/look-and-feel/org.kde.rebreeze.desktop" "$DATA/rebreeze"
echo "• Theme files removed"

dbus-send --session --type=method_call --dest=org.kde.KWin /KWin org.kde.KWin.reconfigure 2>/dev/null || true
[[ -d /usr/share/sddm/themes/rebreeze ]] && echo "Note: the sign-in screen remains – remove it with ./sddm.sh --remove (sudo)."
echo "Done. Please log out and back in once so panels and apps reload."
