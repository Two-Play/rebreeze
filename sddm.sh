#!/usr/bin/env bash
# ReBreeze – sign-in screen (SDDM). Installing needs sudo once,
# because SDDM themes live system-wide under /usr/share/sddm/themes.
#
#   ./sddm.sh                     install and activate (accent as the active color scheme)
#   ./sddm.sh --accent Petrol     Accent: Platin | Petrol | Bernstein | Eisblau
#   ./sddm.sh --wallpaper FILE    other background image (default: current Plasma wallpaper,
#                                 heavily blurred). The image is copied into the theme
#                                 folder, where every user of the computer can read it.
#   ./sddm.sh --no-wallpaper      no image: dark background with color shimmer
#   ./sddm.sh --weather Hamburg   weather widget on the lock view (city; "" = off)
#   ./sddm.sh --test              only preview in a window, install nothing
#   ./sddm.sh --remove            remove and re-activate the previous theme
#   ./sddm.sh --screens           only hand the screen layout over to SDDM (also done
#                                 on install): main screen, positions, screens turned off
set -euo pipefail
cd "$(dirname "$(readlink -f "$0")")"

THEMES=/usr/share/sddm/themes
TARGET="$THEMES/rebreeze"
SDDM_CONF=/etc/sddm.conf.d/kde_settings.conf

ACCENT=""
WALLPAPER=""
USE_WALLPAPER=1
WEATHER=unset
MODE=install
while [[ $# -gt 0 ]]; do
    case "$1" in
        --accent) ACCENT="${2:?Accent value missing}"; shift 2 ;;
        --wallpaper) WALLPAPER="${2:?Image value missing}"; shift 2 ;;
        --no-wallpaper) USE_WALLPAPER=0; shift ;;
        --weather) WEATHER="${2?City missing}"; shift 2 ;;
        --test) MODE=test; shift ;;
        --remove) MODE=remove; shift ;;
        --screens) MODE=screens; shift ;;
        -h|--help) sed -n '2,16p' "$0"; exit 0 ;;
        *) echo "Unknown option: $1" >&2; exit 1 ;;
    esac
done

# Without SDDM there is nothing to theme. Fedora 45 KDE signs in with Plasma
# Login Manager; there the script ended without a word (a sed on a file
# that is not there, under "set -e").
if [[ ! -d /usr/share/sddm ]] && ! command -v sddm >/dev/null 2>&1; then
    dm=$(basename "$(readlink -f /etc/systemd/system/display-manager.service 2>/dev/null)" .service)
    echo "SDDM is not installed on this computer${dm:+ (it signs in with $dm)}." >&2
    echo "The ReBreeze sign-in screen is a theme for SDDM only; nothing was changed." >&2
    exit 1
fi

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
        printf '[Theme]\nCurrent=%s\n' "$1" | sudo tee /etc/sddm.conf.d/rebreeze.conf >/dev/null
    fi
}

# SDDM runs its own KWin as the user "sddm", which knows nothing of the
# screen layout set in Plasma: it turns on every screen and may show the
# sign-in on the wrong one. Like "Apply Plasma settings" in the KDE module,
# hand over KWin's output configuration (main screen, positions, scale).
sync_screens() {
    local src="${XDG_CONFIG_HOME:-$HOME/.config}/kwinoutputconfig.json"
    local home
    home=$(getent passwd sddm | cut -d: -f6)
    if [[ ! -f "$src" || -z "$home" ]]; then
        echo "• Screen layout not handed over (no $src or no user sddm)"
        return
    fi
    sudo install -d -m 755 -o sddm -g sddm "$home/.config"
    sudo install -m 644 -o sddm -g sddm "$src" "$home/.config/kwinoutputconfig.json"
    command -v restorecon >/dev/null && sudo restorecon -R "$home/.config" || true
    echo "• Screen layout handed over to SDDM – sign-in on the main screen from the next log-out"
}

if [[ $MODE == screens ]]; then
    sync_screens
    exit 0
fi

if [[ $MODE == remove ]]; then
    PREV=$(cat "$TARGET/.previous" 2>/dev/null || echo breeze)
    [[ "$PREV" == rebreeze || ! -d "$THEMES/$PREV" ]] && PREV=breeze
    set_theme "$PREV"
    sudo rm -rf "$TARGET" /etc/sddm.conf.d/rebreeze.conf
    echo "• Sign-in screen removed, active theme is now: $PREV"
    exit 0
fi

# Take the accent from the active ReBreeze color scheme
if [[ -z "$ACCENT" ]]; then
    SCHEME=$(kreadconfig6 --file kdeglobals --group General --key ColorScheme 2>/dev/null || true)
    ACCENT="${SCHEME#ReBreeze}"
    ACCENT="${ACCENT%Light}"
    [[ "$SCHEME" == ReBreeze* ]] || ACCENT=Eisblau
fi
case "$ACCENT" in
    Platin) HEX="#e4e4e7" ;;
    Petrol) HEX="#5ec4b6" ;;
    Bernstein) HEX="#f0b45a" ;;
    Eisblau) HEX="#60cdff" ;;
    *) echo "Unknown accent '$ACCENT'. Valid: Platin, Petrol, Bernstein, Eisblau" >&2; exit 1 ;;
esac

# Find the current Plasma wallpaper (image file or wallpaper package)
plasma_wallpaper() {
    local img
    img=$(sed -n '/\[Wallpaper\]\[org.kde.image\]\[General\]/,/^\[/ s/^Image=//p' \
          "${XDG_CONFIG_HOME:-$HOME/.config}/plasma-org.kde.plasma.desktop-appletsrc" 2>/dev/null | head -1)
    img="${img#file://}"
    if [[ -d "$img" ]]; then        # Package: largest image from contents/images
        img=$(ls -S "$img"/contents/images/* 2>/dev/null | head -1)
    fi
    [[ -f "$img" ]] && echo "$img"
}
if [[ $USE_WALLPAPER -eq 1 && -z "$WALLPAPER" ]]; then
    WALLPAPER=$(plasma_wallpaper || true)
    [[ -n "$WALLPAPER" ]] && echo "• Background: $WALLPAPER"
fi
[[ $USE_WALLPAPER -eq 1 ]] || WALLPAPER=""

# Assemble the theme in a staging folder
STAGE=$(mktemp -d)
trap 'rm -rf "$STAGE"' EXIT
cp -r sddm/rebreeze "$STAGE/rebreeze"
BG=""
if [[ -n "$WALLPAPER" ]]; then
    [[ -r "$WALLPAPER" ]] || { echo "Image not readable: $WALLPAPER" >&2; exit 1; }
    EXT="${WALLPAPER##*.}"
    cp "$WALLPAPER" "$STAGE/rebreeze/background.$EXT"
    BG="$TARGET/background.$EXT"
    [[ $MODE == test ]] && BG="$STAGE/rebreeze/background.$EXT"
fi
# Weather city: keep the one from the last installation unless given
if [[ "$WEATHER" == unset ]]; then
    WEATHER=$(sed -n 's/^weatherLocation=//p' "$TARGET/theme.conf.user" 2>/dev/null | tail -1)
fi
printf '[General]\naccent=%s\nbackground=%s\nweatherLocation=%s\n' "$HEX" "$BG" "$WEATHER" > "$STAGE/rebreeze/theme.conf.user"

if [[ $MODE == test ]]; then
    echo "Preview in a window (close with Alt+F4) – signing in has no effect in test mode."
    sddm-greeter-qt6 --test-mode --theme "$STAGE/rebreeze"
    exit 0
fi

PREV=$(current_theme)
# the theme that was active before the first installation: kept over a reinstall
OLD_PREV=$(cat "$TARGET/.previous" 2>/dev/null || true)
[[ -z "$PREV" || "$PREV" == rebreeze ]] && PREV="$OLD_PREV"
echo "Installing to $TARGET (sudo) …"
sudo rm -rf "$TARGET"
sudo cp -r "$STAGE/rebreeze" "$TARGET"
[[ -n "$PREV" && "$PREV" != rebreeze ]] && echo "$PREV" | sudo tee "$TARGET/.previous" >/dev/null
sudo chmod -R a+rX "$TARGET"
set_theme rebreeze
sync_screens
echo "• ReBreeze sign-in screen active (accent $ACCENT) – visible at the next log-out"
