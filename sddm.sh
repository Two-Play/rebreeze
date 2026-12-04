#!/usr/bin/env bash
# Anthrazit – Anmeldebildschirm (SDDM). Installieren braucht einmal sudo,
# weil SDDM-Themes systemweit unter /usr/share/sddm/themes liegen.
#
#   ./sddm.sh                     installieren und aktivieren (Akzent wie das aktive Farbschema)
#   ./sddm.sh --accent Petrol     Akzent: Platin | Petrol | Bernstein | Eisblau
#   ./sddm.sh --wallpaper BILD    anderes Hintergrundbild (Standard: aktuelles Plasma-Hintergrundbild,
#                                 stark weichgezeichnet wie bei macOS/Windows)
#   ./sddm.sh --no-wallpaper      ohne Bild: dunkler Hintergrund mit Farbschimmer
#   ./sddm.sh --test              nur im Fenster ansehen, nichts installieren
#   ./sddm.sh --remove            entfernen und das vorherige Theme wieder aktivieren
set -euo pipefail
cd "$(dirname "$(readlink -f "$0")")"

THEMES=/usr/share/sddm/themes
TARGET="$THEMES/anthrazit"
SDDM_CONF=/etc/sddm.conf.d/kde_settings.conf

ACCENT=""
WALLPAPER=""
USE_WALLPAPER=1
MODE=install
while [[ $# -gt 0 ]]; do
    case "$1" in
        --accent) ACCENT="${2:?Akzent fehlt}"; shift 2 ;;
        --wallpaper) WALLPAPER="${2:?Bild fehlt}"; shift 2 ;;
        --no-wallpaper) USE_WALLPAPER=0; shift ;;
        --test) MODE=test; shift ;;
        --remove) MODE=remove; shift ;;
        -h|--help) sed -n '2,11p' "$0"; exit 0 ;;
        *) echo "Unbekannte Option: $1" >&2; exit 1 ;;
    esac
done

current_theme() {
    sed -n '/^\[Theme\]/,/^\[/ s/^Current=//p' /etc/sddm.conf /etc/sddm.conf.d/*.conf 2>/dev/null | tail -1
}
set_theme() {
    if [[ -f "$SDDM_CONF" ]] && grep -q '^\[Theme\]' "$SDDM_CONF"; then
        if sed -n '/^\[Theme\]/,/^\[/p' "$SDDM_CONF" | grep -q '^Current='; then
            sudo sed -i "/^\[Theme\]/,/^\[/ s/^Current=.*/Current=$1/" "$SDDM_CONF"
        else
            sudo sed -i "/^\[Theme\]/a Current=$1" "$SDDM_CONF"
        fi
    else
        sudo mkdir -p /etc/sddm.conf.d
        printf '[Theme]\nCurrent=%s\n' "$1" | sudo tee /etc/sddm.conf.d/anthrazit.conf >/dev/null
    fi
}

if [[ $MODE == remove ]]; then
    PREV=$(cat "$TARGET/.previous" 2>/dev/null || echo breeze)
    [[ "$PREV" == anthrazit || ! -d "$THEMES/$PREV" ]] && PREV=breeze
    set_theme "$PREV"
    sudo rm -rf "$TARGET" /etc/sddm.conf.d/anthrazit.conf
    echo "• Anmeldebildschirm entfernt, aktiv ist wieder: $PREV"
    exit 0
fi

# Akzent aus dem aktiven Anthrazit-Farbschema übernehmen
if [[ -z "$ACCENT" ]]; then
    SCHEME=$(kreadconfig6 --file kdeglobals --group General --key ColorScheme 2>/dev/null || true)
    ACCENT="${SCHEME#Anthrazit}"
    [[ "$SCHEME" == Anthrazit* ]] || ACCENT=Platin
fi
case "$ACCENT" in
    Platin) HEX="#e4e4e7" ;;
    Petrol) HEX="#5ec4b6" ;;
    Bernstein) HEX="#f0b45a" ;;
    Eisblau) HEX="#8fb4ff" ;;
    *) echo "Unbekannter Akzent '$ACCENT'. Möglich: Platin, Petrol, Bernstein, Eisblau" >&2; exit 1 ;;
esac

# Aktuelles Plasma-Hintergrundbild finden (Bilddatei oder Hintergrund-Paket)
plasma_wallpaper() {
    local img
    img=$(sed -n '/\[Wallpaper\]\[org.kde.image\]\[General\]/,/^\[/ s/^Image=//p' \
          "${XDG_CONFIG_HOME:-$HOME/.config}/plasma-org.kde.plasma.desktop-appletsrc" 2>/dev/null | head -1)
    img="${img#file://}"
    if [[ -d "$img" ]]; then        # Paket: größtes Bild aus contents/images
        img=$(ls -S "$img"/contents/images/* 2>/dev/null | head -1)
    fi
    [[ -f "$img" ]] && echo "$img"
}
if [[ $USE_WALLPAPER -eq 1 && -z "$WALLPAPER" ]]; then
    WALLPAPER=$(plasma_wallpaper || true)
    [[ -n "$WALLPAPER" ]] && echo "• Hintergrund: $WALLPAPER"
fi
[[ $USE_WALLPAPER -eq 1 ]] || WALLPAPER=""

# Theme in einem Zwischenordner zusammenstellen
STAGE=$(mktemp -d)
trap 'rm -rf "$STAGE"' EXIT
cp -r sddm/anthrazit "$STAGE/anthrazit"
BG=""
if [[ -n "$WALLPAPER" ]]; then
    [[ -r "$WALLPAPER" ]] || { echo "Bild nicht lesbar: $WALLPAPER" >&2; exit 1; }
    EXT="${WALLPAPER##*.}"
    cp "$WALLPAPER" "$STAGE/anthrazit/background.$EXT"
    BG="$TARGET/background.$EXT"
    [[ $MODE == test ]] && BG="$STAGE/anthrazit/background.$EXT"
fi
printf '[General]\naccent=%s\nbackground=%s\n' "$HEX" "$BG" > "$STAGE/anthrazit/theme.conf.user"

if [[ $MODE == test ]]; then
    echo "Vorschau im Fenster (schließen mit Alt+F4) – Anmelden ist im Testmodus ohne Wirkung."
    sddm-greeter-qt6 --test-mode --theme "$STAGE/anthrazit"
    exit 0
fi

PREV=$(current_theme)
echo "Installiere nach $TARGET (sudo) …"
sudo rm -rf "$TARGET"
sudo cp -r "$STAGE/anthrazit" "$TARGET"
[[ -n "$PREV" && "$PREV" != anthrazit ]] && echo "$PREV" | sudo tee "$TARGET/.previous" >/dev/null
sudo chmod -R a+rX "$TARGET"
set_theme anthrazit
echo "• Anmeldebildschirm Anthrazit aktiv (Akzent $ACCENT) – sichtbar bei der nächsten Abmeldung"
