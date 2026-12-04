#!/usr/bin/env bash
# Anthrazit – installiert und aktiviert das Theme für den aktuellen Benutzer.
# Kein sudo nötig, alles landet in ~/.local/share bzw. ~/.config.
#
#   ./install.sh                  Platin-Akzent, Panels bleiben unverändert
#   ./install.sh --accent Petrol  Akzent: Platin | Petrol | Bernstein | Eisblau
#   ./install.sh --layout         zusätzlich das zentrierte Panel anlegen (ERSETZT
#                                 alle Panels, angeheftete Apps und Widgets; fragt nach)
#   ./install.sh --sound tiefe    Klänge: glas (hell, kurz) | tiefe (voluminös, mit Bass) | aura (rund und luftig)
#   ./install.sh --files-only     nur Dateien kopieren, nichts aktivieren
set -euo pipefail

cd "$(dirname "$(readlink -f "$0")")"

ACCENT="Platin"
APPLY_LAYOUT=0
FILES_ONLY=0
SOUND="glas"
while [[ $# -gt 0 ]]; do
    case "$1" in
        --accent) ACCENT="${2:?Akzent fehlt}"; shift 2 ;;
        --layout) APPLY_LAYOUT=1; shift ;;
        --files-only) FILES_ONLY=1; shift ;;
        --sound) SOUND="${2:?Variante fehlt}"; shift 2 ;;
        -h|--help) sed -n '2,11p' "$0"; exit 0 ;;
        *) echo "Unbekannte Option: $1" >&2; exit 1 ;;
    esac
done

SCHEME="Anthrazit${ACCENT}"
if [[ ! -f "colors/${SCHEME}.colors" ]]; then
    echo "Unbekannter Akzent '${ACCENT}'. Möglich: Platin, Petrol, Bernstein, Eisblau" >&2
    exit 1
fi
case "$SOUND" in
    glas)  SOUND_THEME="Anthrazit" ;;
    tiefe) SOUND_THEME="AnthrazitTiefe" ;;
    aura)  SOUND_THEME="AnthrazitAura" ;;
    *) echo "Unbekannte Klang-Variante '${SOUND}'. Möglich: glas, tiefe, aura" >&2; exit 1 ;;
esac

DATA="${XDG_DATA_HOME:-$HOME/.local/share}"
CONF="${XDG_CONFIG_HOME:-$HOME/.config}"
LNF_ID="org.kde.anthrazit.desktop"

for cmd in kwriteconfig6 plasma-apply-lookandfeel plasma-apply-colorscheme; do
    command -v "$cmd" >/dev/null || { echo "Fehlt: $cmd" >&2; exit 1; }
done
if ! command -v klassy-settings >/dev/null; then
    echo "Klassy ist nicht installiert – es wird für Fensterdekoration und Anwendungsstil benötigt." >&2
    exit 1
fi

# --- Sicherung der bisherigen Einstellungen (nur beim ersten Mal) -----------
BACKUP="$DATA/anthrazit/backup"
if [[ ! -d "$BACKUP" ]]; then
    mkdir -p "$BACKUP"
    for f in kdeglobals kwinrc plasmarc kcminputrc klaunchrc klassy/klassyrc plasma-org.kde.plasma.desktop-appletsrc plasmashellrc; do
        if [[ -f "$CONF/$f" ]]; then
            mkdir -p "$BACKUP/$(dirname "$f")"
            cp -a "$CONF/$f" "$BACKUP/$f"
        fi
    done
    echo "• Sicherung angelegt: $BACKUP"
fi

# --- Dateien installieren -----------------------------------------------------
mkdir -p "$DATA/color-schemes" "$DATA/plasma/desktoptheme" "$DATA/plasma/look-and-feel" "$DATA/anthrazit"
cp colors/Anthrazit*.colors "$DATA/color-schemes/"
rm -rf "$DATA/plasma/desktoptheme/anthrazit" "$DATA/plasma/look-and-feel/$LNF_ID"
cp -r desktoptheme/anthrazit "$DATA/plasma/desktoptheme/anthrazit"
cp -r "look-and-feel/$LNF_ID" "$DATA/plasma/look-and-feel/$LNF_ID"
cp klassy/Anthrazit.klpw klassy/anthrazit.klassyrc "$DATA/anthrazit/"
# Icon-Theme: Breeze Dark mit Ordnern in kräftiger Akzentfarbe
python3 tools/gen-icons.py --accent "$ACCENT" --out "$DATA/icons/Anthrazit" >/dev/null
# Sound-Theme: synthetisierte, weiche Klänge (braucht numpy und ffmpeg)
SOUNDS=0
if python3 -c "import numpy" 2>/dev/null && command -v ffmpeg >/dev/null; then
    python3 tools/gen-sounds.py --variant glas --out "$DATA/sounds/Anthrazit" >/dev/null \
        && python3 tools/gen-sounds.py --variant tiefe --out "$DATA/sounds/AnthrazitTiefe" >/dev/null \
        && python3 tools/gen-sounds.py --variant aura --out "$DATA/sounds/AnthrazitAura" >/dev/null \
        && SOUNDS=1
else
    echo "• Sound-Theme übersprungen (numpy oder ffmpeg fehlt)"
fi
echo "• Dateien installiert"

[[ $FILES_ONLY -eq 1 ]] && { echo "Fertig (nur Dateien)."; exit 0; }

# --- Global Theme anwenden (ohne Panel-Layout, außer mit --layout) -----------
if [[ $APPLY_LAYOUT -eq 1 ]]; then
    echo "ACHTUNG: --layout ersetzt ALLE Panels. Angeheftete Apps, Widgets, Popup-Größen"
    echo "und das Hintergrundbild werden auf die Anthrazit-Vorgabe zurückgesetzt."
    read -r -p "Wirklich fortfahren? [j/N] " answer
    [[ "$answer" =~ ^[jJyY]$ ]] || { echo "Abgebrochen – ohne --layout erneut starten."; exit 1; }
    plasma-apply-lookandfeel --apply "$LNF_ID" --resetLayout
    echo "• Global Theme inkl. zentriertem Panel angewendet"
else
    plasma-apply-lookandfeel --apply "$LNF_ID"
    echo "• Global Theme angewendet (Panels unverändert)"
fi
plasma-apply-colorscheme "$SCHEME" >/dev/null
/usr/libexec/plasma-changeicons Anthrazit >/dev/null 2>&1 \
    || kwriteconfig6 --file kdeglobals --group Icons --key Theme Anthrazit
echo "• Farbschema $SCHEME und Icon-Theme Anthrazit angewendet"
if [[ $SOUNDS -eq 1 ]]; then
    kwriteconfig6 --file kdeglobals --group Sounds --key Theme "$SOUND_THEME"
    # GTK-Apps (libcanberra) lesen das Sound-Theme aus ihrer eigenen Einstellung
    for g in "$CONF/gtk-3.0/settings.ini" "$CONF/gtk-4.0/settings.ini"; do
        [[ -f "$g" ]] && sed -i "s/^gtk-sound-theme-name=.*/gtk-sound-theme-name=$SOUND_THEME/" "$g" || true
    done
    # GTK unter Wayland nimmt das Theme aus GSettings, nicht aus settings.ini
    gsettings set org.gnome.desktop.sound theme-name "$SOUND_THEME" 2>/dev/null || true
    # Der Lautstärke-Tick liegt im Klang-Zwischenspeicher von PipeWire und
    # bliebe sonst der alte Klang
    pactl remove-sample audio-volume-change 2>/dev/null || true
    echo "• Sound-Theme $SOUND_THEME angewendet"
fi

# Panels durchscheinend (Acryl), sonst bleiben Panel und Startmenü deckend,
# sobald ein Fenster maximiert ist. Danach Theme-Cache leeren, damit Plasma
# geänderte Grafiken sicher neu lädt.
dbus-send --session --type=method_call --dest=org.kde.plasmashell /PlasmaShell \
    org.kde.PlasmaShell.evaluateScript string:'panels().forEach(function (p) { p.opacity = "translucent"; });' 2>/dev/null || true
rm -f "${XDG_CACHE_HOME:-$HOME/.cache}/plasma_theme_anthrazit.kcache"
plasma-apply-desktoptheme anthrazit >/dev/null 2>&1 || true
echo "• Panels durchscheinend, Plasma-Theme neu geladen"
echo "• Farbschema: $SCHEME"

# --- Klassy: Fensterdekoration (Windows-artige Buttons) ---------------------
# Das Preset passt zu der Klassy-Version, für die es erzeugt wurde
# (tools/gen-klassy.py). Nach einem Klassy-Update ggf. neu erzeugen.
if klassy-settings -f -i "$PWD/klassy/Anthrazit.klpw" >/dev/null 2>&1 \
   && klassy-settings -w "Anthrazit" >/dev/null 2>&1; then
    echo "• Klassy-Preset „Anthrazit“ geladen"
else
    echo "• Klassy-Preset konnte nicht geladen werden – schreibe Einstellungen direkt"
    group=""
    while IFS= read -r line; do
        [[ -z "$line" || "$line" == \#* ]] && continue
        if [[ "$line" =~ ^\[(.*)\]$ ]]; then group="${BASH_REMATCH[1]}"; continue; fi
        kwriteconfig6 --file klassy/klassyrc --group "$group" --key "${line%%=*}" "${line#*=}"
    done < klassy/anthrazit.klassyrc
fi

# --- Klassy: Anwendungsstil (Radius der Bedienelemente, Menü-Blur) -----------
# Diese Werte gehören nicht zum Deko-Preset und werden immer gesetzt.
sed -n '/^\[Style\]/,/^\[/p' klassy/anthrazit.klassyrc | grep '=' | while IFS= read -r line; do
    kwriteconfig6 --file klassy/klassyrc --group Style --key "${line%%=*}" "${line#*=}"
done
echo "• Klassy-Anwendungsstil: Radius 5 px, flache Buttons, Menü-Blur"

# --- KWin: Buttons rechts wie bei Windows, keine Fensterränder, Blur an -------
kwriteconfig6 --file kwinrc --group org.kde.kdecoration2 --key ButtonsOnLeft "M"
kwriteconfig6 --file kwinrc --group org.kde.kdecoration2 --key ButtonsOnRight "IAX"
kwriteconfig6 --file kwinrc --group org.kde.kdecoration2 --key BorderSize "None"
kwriteconfig6 --file kwinrc --group org.kde.kdecoration2 --key BorderSizeAuto --type bool false
kwriteconfig6 --file kwinrc --group Plugins --key blurEnabled --type bool true
kwriteconfig6 --file kwinrc --group Plugins --key contrastEnabled --type bool true

# --- Startfeedback: hüpfendes App-Icon statt drehendem Lade-Cursor -----------
kwriteconfig6 --file klaunchrc --group FeedbackStyle --key BusyCursor --type bool true
kwriteconfig6 --file klaunchrc --group BusyCursorSettings --key Bouncing --type bool true
kwriteconfig6 --file klaunchrc --group BusyCursorSettings --key Blinking --type bool false
echo "• Startfeedback: hüpfendes App-Icon"

# --- KWin-Skript: Anwendungsstarter genau in der Bildschirmmitte öffnen -------
kpackagetool6 --type KWin/Script --upgrade kwin/anthrazit-center-launcher >/dev/null 2>&1 \
    || kpackagetool6 --type KWin/Script --install kwin/anthrazit-center-launcher >/dev/null
kwriteconfig6 --file kwinrc --group Plugins --key anthrazit-center-launcherEnabled --type bool true
echo "• KWin-Skript „Starter zentrieren“ aktiv"

# --- KWin-Effekt: Lautstärke-/Helligkeitsanzeige über dem Panel, fährt heraus --
kpackagetool6 --type KWin/Effect --upgrade kwin/anthrazit-osd >/dev/null 2>&1 \
    || kpackagetool6 --type KWin/Effect --install kwin/anthrazit-osd >/dev/null
kwriteconfig6 --file kwinrc --group Plugins --key anthrazit-osdEnabled --type bool true
dbus-send --session --type=method_call --dest=org.kde.KWin /Effects org.kde.kwin.Effects.loadEffect string:anthrazit-osd 2>/dev/null || true
# Kontextmenüs gleiten weich auf (statt nur einzublenden)
kpackagetool6 --type KWin/Effect --upgrade kwin/anthrazit-menus >/dev/null 2>&1 \
    || kpackagetool6 --type KWin/Effect --install kwin/anthrazit-menus >/dev/null
kwriteconfig6 --file kwinrc --group Plugins --key anthrazit-menusEnabled --type bool true
dbus-send --session --type=method_call --dest=org.kde.KWin /Effects org.kde.kwin.Effects.loadEffect string:anthrazit-menus 2>/dev/null || true
echo "• KWin-Effekt „Anthrazit OSD“ aktiv"

# --- Eigene Bildschirmanzeige (animierter Lautstärkebalken) --------------------
# Plasma lädt sein OSD als QML-Modul; ein vorangestellter Suchpfad nur für den
# plasmashell-Dienst ersetzt Osd.qml/OsdItem.qml. Wirksam ab dem nächsten
# Plasma-Start.
OSD_QML="$DATA/anthrazit/qml"
rm -rf "$OSD_QML"
mkdir -p "$OSD_QML/org/kde/plasma/workspace"
cp -r osd/org/kde/plasma/workspace/osd "$OSD_QML/org/kde/plasma/workspace/"
DROPIN="$CONF/systemd/user/plasma-plasmashell.service.d"
mkdir -p "$DROPIN"
printf '# Anthrazit: eigene Bildschirmanzeige vor Plasmas eingebauter laden\n[Service]\nEnvironment=QML_IMPORT_PATH=%s\n' "$OSD_QML" > "$DROPIN/anthrazit.conf"
systemctl --user daemon-reload 2>/dev/null || true
echo "• Eigene Lautstärkeanzeige installiert (aktiv nach Plasma-Neustart/Neuanmeldung)"

dbus-send --session --type=method_call --dest=org.kde.KWin /KWin org.kde.KWin.reconfigure 2>/dev/null || true
echo "• KWin neu konfiguriert"

cat <<EOF

Fertig. Einige Apps übernehmen Stil und Radius erst nach einem Neustart.
Am zuverlässigsten: einmal ab- und wieder anmelden.

Zurück zum vorherigen Zustand: ./uninstall.sh
EOF
