#!/usr/bin/env bash
# Anthrazit – entfernt das Theme und stellt die Einstellungen von vor der
# ersten Installation wieder her.
set -euo pipefail

DATA="${XDG_DATA_HOME:-$HOME/.local/share}"
CONF="${XDG_CONFIG_HOME:-$HOME/.config}"
BACKUP="$DATA/anthrazit/backup"

if [[ -d "$BACKUP" ]]; then
    plasma-apply-lookandfeel --apply org.kde.breezedark.desktop >/dev/null 2>&1 || true
    # Panel-Konfiguration nur bei beendeter Plasma-Shell zurückspielen,
    # sonst schreibt plasmashell beim Beenden seinen Stand darüber.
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
    echo "• Einstellungen aus der Sicherung wiederhergestellt"
else
    echo "• Keine Sicherung gefunden – wechsle auf Breeze Dark"
    plasma-apply-lookandfeel --apply org.kde.breezedark.desktop
fi

kwriteconfig6 --file kwinrc --group Plugins --key anthrazit-center-launcherEnabled --delete
kpackagetool6 --type KWin/Script --remove anthrazit-center-launcher >/dev/null 2>&1 || true
dbus-send --session --type=method_call --dest=org.kde.KWin /Effects org.kde.kwin.Effects.unloadEffect string:anthrazit-osd 2>/dev/null || true
kwriteconfig6 --file kwinrc --group Plugins --key anthrazit-osdEnabled --delete
kpackagetool6 --type KWin/Effect --remove anthrazit-osd >/dev/null 2>&1 || true
dbus-send --session --type=method_call --dest=org.kde.KWin /Effects org.kde.kwin.Effects.unloadEffect string:anthrazit-menus 2>/dev/null || true
kwriteconfig6 --file kwinrc --group Plugins --key anthrazit-menusEnabled --delete
kpackagetool6 --type KWin/Effect --remove anthrazit-menus >/dev/null 2>&1 || true
rm -f "$CONF/systemd/user/plasma-plasmashell.service.d/anthrazit.conf"
rmdir "$CONF/systemd/user/plasma-plasmashell.service.d" 2>/dev/null || true
systemctl --user daemon-reload 2>/dev/null || true
# Anthrazit-Taskleiste: Panel-Konfiguration kommt oben aus der Sicherung zurück
kpackagetool6 --type Plasma/Applet --remove org.kde.anthrazit.tasks >/dev/null 2>&1 || true
# Startfeedback auf KDE-Standard zurück, falls vor Anthrazit keine klaunchrc existierte
[[ -f "$BACKUP/klaunchrc" ]] || rm -f "$CONF/klaunchrc"
rm -f "$DATA"/color-schemes/Anthrazit*.colors
rm -rf "$DATA/icons/Anthrazit"
rm -rf "$DATA/sounds/Anthrazit" "$DATA/sounds/AnthrazitTiefe" "$DATA/sounds/AnthrazitAura"
case "$(gsettings get org.gnome.desktop.sound theme-name 2>/dev/null)" in
    *Anthrazit*) gsettings set org.gnome.desktop.sound theme-name "$(kreadconfig6 --file kdeglobals --group Sounds --key Theme --default ocean)" 2>/dev/null || true ;;
esac
# Sound-Theme kommt mit der kdeglobals zurück; GTK-Einstellung angleichen
SND=$(kreadconfig6 --file kdeglobals --group Sounds --key Theme)
for g in "$CONF/gtk-3.0/settings.ini" "$CONF/gtk-4.0/settings.ini"; do
    [[ -f "$g" ]] && sed -i "s/^gtk-sound-theme-name=Anthrazit\(Tiefe\|Aura\)\?\$/gtk-sound-theme-name=${SND:-ocean}/" "$g" || true
done
# Icon-Theme aus der wiederhergestellten kdeglobals sofort anwenden
ICONS=$(kreadconfig6 --file kdeglobals --group Icons --key Theme)
/usr/libexec/plasma-changeicons "${ICONS:-breeze-dark}" >/dev/null 2>&1 || true
rm -rf "$DATA/plasma/desktoptheme/anthrazit" "$DATA/plasma/look-and-feel/org.kde.anthrazit.desktop" "$DATA/anthrazit"
echo "• Theme-Dateien entfernt"

dbus-send --session --type=method_call --dest=org.kde.KWin /KWin org.kde.KWin.reconfigure 2>/dev/null || true
[[ -d /usr/share/sddm/themes/anthrazit ]] && echo "Hinweis: der Anmeldebildschirm bleibt – entfernen mit ./sddm.sh --remove (sudo)."
echo "Fertig. Bitte einmal ab- und wieder anmelden, damit Panels und Apps neu laden."
