#!/usr/bin/env bash
# ReBreeze – removes the theme and restores the settings from before the
# first installation.
#
#   ./uninstall.sh           asks before it replaces files changed since then
#   ./uninstall.sh --yes     does not ask (the current files are kept as *.pre-uninstall)
set -euo pipefail

DATA="${XDG_DATA_HOME:-$HOME/.local/share}"
CONF="${XDG_CONFIG_HOME:-$HOME/.config}"
BACKUP="$DATA/rebreeze/backup"

ASSUME_YES=0
while [[ $# -gt 0 ]]; do
    case "$1" in
        --yes) ASSUME_YES=1; shift ;;
        -h|--help) sed -n '2,7p' "$0"; exit 0 ;;
        *) echo "Unknown option: $1" >&2; exit 1 ;;
    esac
done

# Nothing installed (no backup, no theme): do not touch the settings at all
if [[ ! -d "$BACKUP" && ! -d "$DATA/rebreeze" && ! -d "$DATA/plasma/look-and-feel/org.kde.rebreeze.desktop" ]]; then
    echo "• ReBreeze is not installed – nothing to remove"
    exit 0
fi

if [[ -d "$BACKUP" ]]; then
    [[ -f "$BACKUP/.complete" ]] || echo "• Note: the backup is from an older install.sh or was cut short – restoring what it holds"
    # What the backup would overwrite: files that changed since the first installation
    CHANGED=()
    while IFS= read -r f; do
        [[ -f "$CONF/$f" ]] && ! cmp -s "$BACKUP/$f" "$CONF/$f" && CHANGED+=("$f")
    done < <(cd "$BACKUP" && find . -type f ! -name .complete | sed 's|^\./||')
    if [[ ${#CHANGED[@]} -gt 0 ]]; then
        echo "These files in $CONF are replaced by their state from before the first"
        echo "installation. The current version is kept next to each as *.pre-uninstall:"
        printf '  %s\n' "${CHANGED[@]}"
        if [[ $ASSUME_YES -ne 1 && -t 0 ]]; then
            read -r -p "Continue? [y/N] " answer
            [[ "$answer" =~ ^[yY]$ ]] || { echo "Aborted – nothing was changed."; exit 1; }
        fi
        for f in "${CHANGED[@]}"; do cp -a "$CONF/$f" "$CONF/$f.pre-uninstall"; done
    fi
    plasma-apply-lookandfeel --apply org.kde.breezedark.desktop >/dev/null 2>&1 || true
    # Restore the panel configuration only when the Plasma shell has stopped,
    # otherwise plasmashell overwrites it with its own state on exit.
    RESTART_SHELL=0
    for f in plasma-org.kde.plasma.desktop-appletsrc plasmashellrc; do
        if [[ -f "$BACKUP/$f" ]] && ! cmp -s "$BACKUP/$f" "$CONF/$f"; then RESTART_SHELL=1; fi
    done
    if [[ $RESTART_SHELL -eq 1 ]]; then
        kquitapp6 plasmashell >/dev/null 2>&1 || true
        # wait until it is gone, or it writes its state over the restored files
        for _ in $(seq 1 50); do pgrep -x plasmashell >/dev/null || break; sleep 0.2; done
    fi
    (cd "$BACKUP" && find . -type f ! -name .complete) | while IFS= read -r f; do
        mkdir -p "$CONF/$(dirname "$f")"
        cp -a "$BACKUP/$f" "$CONF/$f"
    done
    [[ $RESTART_SHELL -eq 1 ]] && { systemctl --user start plasma-plasmashell.service 2>/dev/null || { kstart plasmashell >/dev/null 2>&1 & disown; }; }
    echo "• Settings restored from backup"
elif [[ "$(kreadconfig6 --file kdeglobals --group KDE --key LookAndFeelPackage 2>/dev/null)" == org.kde.rebreeze.desktop ]]; then
    echo "• No backup found – switching to Breeze Dark"
    plasma-apply-lookandfeel --apply org.kde.breezedark.desktop
else
    echo "• No backup found, and ReBreeze is not the active theme – settings stay as they are"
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
# ReBreeze start menu (./startmenu.sh enable) and the translations of the widgets
kpackagetool6 --type Plasma/Applet --remove org.kde.rebreeze.startmenu >/dev/null 2>&1 || true
rm -f "$DATA/locale/de/LC_MESSAGES/plasma_applet_org.kde.rebreeze.startmenu.mo" \
      "$DATA/locale/de/LC_MESSAGES/plasma_applet_org.kde.rebreeze.tasks.mo"
# Window management (./windows.sh enable): its settings in kwinrc and KWin's shortcuts
# back as they were, snap layouts, window switcher and desktop shortcuts removed
"$(dirname "$(readlink -f "$0")")/windows.sh" uninstall >/dev/null 2>&1 || true
# ReBreeze date and time (./datetime.sh enable): the panel configuration above is restored from the backup
kpackagetool6 --type Plasma/Applet --remove org.kde.rebreeze.datetime >/dev/null 2>&1 || true
rm -f "$DATA/locale/de/LC_MESSAGES/plasma_applet_org.kde.rebreeze.datetime.mo"
# Store update watcher (./store.sh install): no longer start it with the session
pkill -x -f "$HOME/.local/bin/rebreeze-store --notifier" 2>/dev/null || true
rm -f "$CONF/autostart/org.kde.rebreeze.store.notifier.desktop"
# older builds put a copy where no session looks
rm -f "$HOME/.local/etc/xdg/autostart/org.kde.rebreeze.store.notifier.desktop"
HERE="$(dirname "$(readlink -f "$0")")"
# ReBreeze Fluent icon theme and the units that make its folders follow the accent
"$HERE/icons.sh" uninstall || true
# Dialog style (./widgetstyle.sh install): plug-in and the environment.d file
[[ -f "$CONF/environment.d/rebreeze-widgetstyle.conf" ]] && { "$HERE/widgetstyle.sh" uninstall || true; }
# Password prompt (./polkitagent.sh install): remove the drop-in, KDE's agent comes back
[[ -f "$CONF/systemd/user/plasma-polkit-agent.service.d/rebreeze.conf" ]] && { "$HERE/polkitagent.sh" uninstall || true; }
# Clipboard popups (./clipboard.sh enable): Meta+V and Meta+. go back to their former
# owners, the widget leaves the system tray
[[ -f "$DATA/applications/org.kde.rebreeze.clipboard.desktop" ]] && { "$HERE/clipboard.sh" disable || true; }
# Lock screen and log-out dialog (./lockscreen.sh enable): package, drop-in, D-Bus file, its one setting
[[ -d "$DATA/rebreeze/lockscreen" || -d "$DATA/plasma/shells/org.kde.rebreeze.lockscreen" ]] && { "$HERE/lockscreen.sh" disable || true; }
# The apps' shared library (ReBreezeUi) goes with the last app that uses it
# (./<app>.sh uninstall); here only if none is left. The apps themselves stay.
( cd "$HERE" && PREFIX="$HOME/.local" && TOOLBOX="${TOOLBOX:-rebreeze-dev}" && . tools/build.sh && rebreeze_uninstalled ) || true
rm -f "$DATA"/color-schemes/ReBreeze*.colors
# GTK colour chooser style: our CSS file and its @import line in gtk.css (host and Flatpak apps)
bash "$HERE/tools/gtk-colorchooser.sh" remove || true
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
