#!/usr/bin/env bash
# ReBreeze – installs and activates the theme for the current user.
# No sudo needed, everything goes to ~/.local/share or ~/.config.
#
#   ./install.sh                  dark, Eisblau accent (ice blue), panels stay unchanged
#   ./install.sh --accent Petrol  Accent: Eisblau | Platin | Petrol | Bernstein
#   ./install.sh --light          the light colour scheme instead of the dark one
#   ./install.sh --layout         also create the centered panel (REPLACES
#                                 all panels, pinned apps and widgets; asks first)
#   ./install.sh --sound tiefe    Sounds: glas (bright, short) | tiefe (full, with bass) | aura (round and airy)
#   ./install.sh --files-only     only copy files, activate nothing
#   ./install.sh --layout --yes   do not ask before replacing the panels
#                                 (the setup assistant asked already)
set -euo pipefail

cd "$(dirname "$(readlink -f "$0")")"

ACCENT="Eisblau"
LIGHT=0
APPLY_LAYOUT=0
FILES_ONLY=0
ASSUME_YES=0
SOUND="glas"
while [[ $# -gt 0 ]]; do
    case "$1" in
        --accent) ACCENT="${2:?Accent value missing}"; shift 2 ;;
        --layout) APPLY_LAYOUT=1; shift ;;
        --light) LIGHT=1; shift ;;
        --files-only) FILES_ONLY=1; shift ;;
        --yes) ASSUME_YES=1; shift ;;
        --sound) SOUND="${2:?Variant value missing}"; shift 2 ;;
        -h|--help) sed -n '2,13p' "$0"; exit 0 ;;
        *) echo "Unknown option: $1" >&2; exit 1 ;;
    esac
done

SCHEME="ReBreeze${ACCENT}"
[[ $LIGHT -eq 1 ]] && SCHEME="${SCHEME}Light"
if [[ ! -f "colors/${SCHEME}.colors" ]]; then
    echo "Unknown accent '${ACCENT}'. Valid: Eisblau, Platin, Petrol, Bernstein" >&2
    exit 1
fi
case "$SOUND" in
    glas)  SOUND_THEME="ReBreeze" ;;
    tiefe) SOUND_THEME="ReBreezeTiefe" ;;
    aura)  SOUND_THEME="ReBreezeAura" ;;
    *) echo "Unknown sound variant '${SOUND}'. Valid: glas, tiefe, aura" >&2; exit 1 ;;
esac

DATA="${XDG_DATA_HOME:-$HOME/.local/share}"
CONF="${XDG_CONFIG_HOME:-$HOME/.config}"
LNF_ID="org.kde.rebreeze.desktop"

for cmd in kwriteconfig6 plasma-apply-lookandfeel plasma-apply-colorscheme; do
    command -v "$cmd" >/dev/null || { echo "Missing: $cmd" >&2; exit 1; }
done
if ! command -v klassy-settings >/dev/null; then
    echo "Klassy is not installed – it is required for the window decoration and application style." >&2
    exit 1
fi

# --- Install files ------------------------------------------------------------
mkdir -p "$DATA/color-schemes" "$DATA/plasma/desktoptheme" "$DATA/plasma/look-and-feel" "$DATA/rebreeze"
cp colors/ReBreeze*.colors "$DATA/color-schemes/"
rm -rf "$DATA/plasma/look-and-feel/$LNF_ID"
# Plasma theme: copy next to it and swap in one step, so the running Plasma never
# finds it missing (it would fall back to Breeze until the next restart)
THEME_DIR="$DATA/plasma/desktoptheme/rebreeze"
rm -rf "$THEME_DIR.new"
cp -r desktoptheme/rebreeze "$THEME_DIR.new"
if [[ -d "$THEME_DIR" ]] && mv -T --exchange "$THEME_DIR.new" "$THEME_DIR" 2>/dev/null; then
    rm -rf "$THEME_DIR.new"
else
    rm -rf "$THEME_DIR"
    mv -T "$THEME_DIR.new" "$THEME_DIR"
fi
# the same with square corners (Settings → Personalisation → Rounded corners)
rm -rf "$DATA/plasma/desktoptheme/rebreeze-square"
cp -r desktoptheme/rebreeze-square "$DATA/plasma/desktoptheme/rebreeze-square"
cp -r "look-and-feel/$LNF_ID" "$DATA/plasma/look-and-feel/$LNF_ID"
cp klassy/ReBreeze.klpw klassy/rebreeze.klassyrc "$DATA/rebreeze/"
# Icon theme: Breeze Dark (Breeze when light) with folders in a strong accent color
ICON_ARGS=()
[[ $LIGHT -eq 1 ]] && ICON_ARGS=(--light)
python3 tools/gen-icons.py --accent "$ACCENT" "${ICON_ARGS[@]}" --out "$DATA/icons/ReBreeze" >/dev/null
# Keep the own icon theme (./icons.sh) if it is in use, with folders in the new accent
ICON_THEME="ReBreeze"
if [[ "$(kreadconfig6 --file kdeglobals --group Icons --key Theme 2>/dev/null)" == ReBreezeFluent \
      && -d "$DATA/icons/ReBreezeFluent" ]]; then
    ICON_THEME="ReBreezeFluent"
    # the folders in the colour chosen with ./icons.sh (not the accent of this run)
    ./icons.sh files >/dev/null
fi
# Sound theme: synthesized, soft sounds (requires numpy and ffmpeg)
SOUNDS=0
if python3 -c "import numpy" 2>/dev/null && command -v ffmpeg >/dev/null; then
    python3 tools/gen-sounds.py --variant glas --out "$DATA/sounds/ReBreeze" >/dev/null \
        && python3 tools/gen-sounds.py --variant tiefe --out "$DATA/sounds/ReBreezeTiefe" >/dev/null \
        && python3 tools/gen-sounds.py --variant aura --out "$DATA/sounds/ReBreezeAura" >/dev/null \
        && SOUNDS=1
else
    echo "• Sound theme skipped (numpy or ffmpeg missing)"
fi
echo "• Files installed"

[[ $FILES_ONLY -eq 1 ]] && { echo "Done (files only)."; exit 0; }

# --- Backup of the previous settings (first run only) -----------------------
# Made only now, when the settings are about to change (not for --files-only).
# The marker ".complete" says the backup was finished; without it (cut short)
# the next run makes it again – the settings are still the original ones then.
BACKUP="$DATA/rebreeze/backup"
if [[ ! -f "$BACKUP/.complete" ]]; then
    mkdir -p "$BACKUP"
    for f in kdeglobals kwinrc plasmarc kcminputrc klaunchrc klassy/klassyrc plasma-org.kde.plasma.desktop-appletsrc plasmashellrc; do
        if [[ -f "$CONF/$f" ]]; then
            mkdir -p "$BACKUP/$(dirname "$f")"
            cp -a "$CONF/$f" "$BACKUP/$f"
        fi
    done
    : > "$BACKUP/.complete"
    echo "• Backup created: $BACKUP"
fi

# --- Apply global theme (without panel layout, unless --layout) --------------
if [[ $APPLY_LAYOUT -eq 1 ]]; then
    echo "WARNING: --layout replaces ALL panels. Pinned apps, widgets, popup sizes"
    echo "and the wallpaper will be reset to the ReBreeze defaults."
    if [[ $ASSUME_YES -eq 1 ]]; then
        answer=y
    else
        read -r -p "Really continue? [y/N] " answer
    fi
    [[ "$answer" =~ ^[yY]$ ]] || { echo "Aborted – start again without --layout."; exit 1; }
    plasma-apply-lookandfeel --apply "$LNF_ID" --resetLayout
    echo "• Global theme incl. centered panel applied"
else
    plasma-apply-lookandfeel --apply "$LNF_ID"
    echo "• Global theme applied (panels unchanged)"
fi
plasma-apply-colorscheme "$SCHEME" >/dev/null
/usr/libexec/plasma-changeicons "$ICON_THEME" >/dev/null 2>&1 \
    || kwriteconfig6 --file kdeglobals --group Icons --key Theme "$ICON_THEME"
echo "• Color scheme $SCHEME and icon theme $ICON_THEME applied"
# GTK colour chooser (<input type="color"> in Firefox/Zen, GTK colour dialogs):
# rounded swatches and accent ring; also for Flatpak GTK apps
bash tools/gtk-colorchooser.sh install "colors/${SCHEME}.colors" || echo "• GTK colour chooser style skipped"
if [[ $SOUNDS -eq 1 ]]; then
    kwriteconfig6 --file kdeglobals --group Sounds --key Theme "$SOUND_THEME"
    # GTK apps (libcanberra) read the sound theme from their own setting
    for g in "$CONF/gtk-3.0/settings.ini" "$CONF/gtk-4.0/settings.ini"; do
        [[ -f "$g" ]] && sed -i "s/^gtk-sound-theme-name=.*/gtk-sound-theme-name=$SOUND_THEME/" "$g" || true
    done
    # GTK under Wayland takes the theme from GSettings, not from settings.ini
    gsettings set org.gnome.desktop.sound theme-name "$SOUND_THEME" 2>/dev/null || true
    # The volume-change tick sits in PipeWire's sound cache and
    # would otherwise keep playing the old sound
    pactl remove-sample audio-volume-change 2>/dev/null || true
    echo "• Sound theme $SOUND_THEME applied"
fi

# Panels translucent (acrylic), otherwise the panel and start menu stay opaque
# once a window is maximized. Then clear the theme cache so Plasma
# reliably reloads changed graphics.
dbus-send --session --type=method_call --dest=org.kde.plasmashell /PlasmaShell \
    org.kde.PlasmaShell.evaluateScript string:'panels().forEach(function (p) { p.opacity = "translucent"; });' 2>/dev/null || true
rm -f "${XDG_CACHE_HOME:-$HOME/.cache}/plasma_theme_rebreeze.kcache"
plasma-apply-desktoptheme rebreeze >/dev/null 2>&1 || true
echo "• Panels translucent, Plasma theme reloaded"
echo "• Color scheme: $SCHEME"

# --- Klassy: window decoration (wide, flat title bar buttons) ---------------
# The preset matches the Klassy version it was generated for
# (tools/gen-klassy.py). After a Klassy update, regenerate it if needed.
if klassy-settings -f -i "$PWD/klassy/ReBreeze.klpw" >/dev/null 2>&1 \
   && klassy-settings -w "ReBreeze" >/dev/null 2>&1; then
    echo "• Klassy preset \"ReBreeze\" loaded"
else
    echo "• Klassy preset could not be loaded – writing settings directly"
    group=""
    while IFS= read -r line; do
        [[ -z "$line" || "$line" == \#* ]] && continue
        if [[ "$line" =~ ^\[(.*)\]$ ]]; then group="${BASH_REMATCH[1]}"; continue; fi
        kwriteconfig6 --file klassy/klassyrc --group "$group" --key "${line%%=*}" "${line#*=}"
    done < klassy/rebreeze.klassyrc
fi

# --- Klassy: application style (control radius, menu blur) ------------------
# These values are not part of the decoration preset and are always set.
sed -n '/^\[Style\]/,/^\[/p' klassy/rebreeze.klassyrc | grep '=' | while IFS= read -r line; do
    kwriteconfig6 --file klassy/klassyrc --group Style --key "${line%%=*}" "${line#*=}"
done
echo "• Klassy application style: 5 px radius, flat buttons, menu blur, slim scroll bars"

# --- Dolphin: calm header, tabs always visible, compact rows -----------------
# Only the keys from dolphin/dolphinrc are set; the old file is kept once.
if [[ -f "$CONF/dolphinrc" && ! -f "$BACKUP/dolphinrc" ]]; then
    cp -a "$CONF/dolphinrc" "$BACKUP/dolphinrc"
fi
group=""
while IFS= read -r line; do
    [[ -z "$line" || "$line" == \#* ]] && continue
    if [[ "$line" =~ ^\[(.*)\]$ ]]; then group="${BASH_REMATCH[1]}"; continue; fi
    kwriteconfig6 --file dolphinrc --group "$group" --key "${line%%=*}" "${line#*=}"
done < dolphin/dolphinrc
echo "• Dolphin: no menu bar, tabs always visible, compact list (restart Dolphin)"

# --- KWin: buttons on the right, no window borders, blur on ----------------
kwriteconfig6 --file kwinrc --group org.kde.kdecoration2 --key ButtonsOnLeft "M"
kwriteconfig6 --file kwinrc --group org.kde.kdecoration2 --key ButtonsOnRight "IAX"
kwriteconfig6 --file kwinrc --group org.kde.kdecoration2 --key BorderSize "None"
kwriteconfig6 --file kwinrc --group org.kde.kdecoration2 --key BorderSizeAuto --type bool false
kwriteconfig6 --file kwinrc --group Plugins --key blurEnabled --type bool true
kwriteconfig6 --file kwinrc --group Plugins --key contrastEnabled --type bool true

# --- Launch feedback: bouncing app icon instead of a spinning busy cursor ----
kwriteconfig6 --file klaunchrc --group FeedbackStyle --key BusyCursor --type bool true
kwriteconfig6 --file klaunchrc --group BusyCursorSettings --key Bouncing --type bool true
kwriteconfig6 --file klaunchrc --group BusyCursorSettings --key Blinking --type bool false
echo "• Launch feedback: bouncing app icon"

# --- KWin script: open the application launcher exactly in the screen center -
kpackagetool6 --type KWin/Script --upgrade kwin/rebreeze-center-launcher >/dev/null 2>&1 \
    || kpackagetool6 --type KWin/Script --install kwin/rebreeze-center-launcher >/dev/null
kwriteconfig6 --file kwinrc --group Plugins --key rebreeze-center-launcherEnabled --type bool true
echo "• KWin script \"Center launcher\" active"

# --- KWin effect: volume/brightness display above the panel, slides out ------
kpackagetool6 --type KWin/Effect --upgrade kwin/rebreeze-osd >/dev/null 2>&1 \
    || kpackagetool6 --type KWin/Effect --install kwin/rebreeze-osd >/dev/null
kwriteconfig6 --file kwinrc --group Plugins --key rebreeze-osdEnabled --type bool true
dbus-send --session --type=method_call --dest=org.kde.KWin /Effects org.kde.kwin.Effects.loadEffect string:rebreeze-osd 2>/dev/null || true
# Context menus slide in smoothly (instead of just fading in)
kpackagetool6 --type KWin/Effect --upgrade kwin/rebreeze-menus >/dev/null 2>&1 \
    || kpackagetool6 --type KWin/Effect --install kwin/rebreeze-menus >/dev/null
kwriteconfig6 --file kwinrc --group Plugins --key rebreeze-menusEnabled --type bool true
dbus-send --session --type=method_call --dest=org.kde.KWin /Effects org.kde.kwin.Effects.loadEffect string:rebreeze-menus 2>/dev/null || true
echo "• KWin effect \"ReBreeze OSD\" active"

# --- Custom on-screen display (animated volume bar) ---------------------------
# Plasma loads its OSD as a QML module; a prepended search path, only for the
# plasmashell service, replaces Osd.qml/OsdItem.qml. Takes effect from the next
# Plasma start.
OSD_QML="$DATA/rebreeze/qml"
rm -rf "$OSD_QML"
mkdir -p "$OSD_QML/org/kde/plasma/workspace"
cp -r osd/org/kde/plasma/workspace/osd "$OSD_QML/org/kde/plasma/workspace/"
# The qmldir names where Plasma's own plug-in lives (Fedora: /usr/lib64/qt6/qml);
# write the path this system uses into the installed copy. Without the plug-in
# there, the "optional" line is dropped.
QT_QML=$(qtpaths6 --query QT_INSTALL_QML 2>/dev/null || true)
OSD_QMLDIR="$OSD_QML/org/kde/plasma/workspace/osd/qmldir"
if [[ -n "$QT_QML" && -f "$QT_QML/org/kde/plasma/workspace/osd/libplasmashell_osd.so" ]]; then
    sed -i "s|^optional plugin plasmashell_osd .*|optional plugin plasmashell_osd $QT_QML/org/kde/plasma/workspace/osd|" "$OSD_QMLDIR"
else
    sed -i '/^optional plugin plasmashell_osd /d' "$OSD_QMLDIR"
fi
DROPIN="$CONF/systemd/user/plasma-plasmashell.service.d"
mkdir -p "$DROPIN"
printf '# ReBreeze: eigene Bildschirmanzeige vor Plasmas eingebauter laden\n[Service]\nEnvironment=QML_IMPORT_PATH=%s\n' "$OSD_QML" > "$DROPIN/rebreeze.conf"
systemctl --user daemon-reload 2>/dev/null || true
echo "• Custom volume display installed (active after Plasma restart/re-login)"

dbus-send --session --type=method_call --dest=org.kde.KWin /KWin org.kde.KWin.reconfigure 2>/dev/null || true
echo "• KWin reconfigured"

cat <<EOF

Done. Some apps only pick up the style and radius after a restart.
Most reliable: log out and back in once.

To revert to the previous state: ./uninstall.sh
EOF
