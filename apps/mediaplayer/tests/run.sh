#!/bin/bash
# Runs tests/pages.qml in a throw-away session: a nested KWin without its
# own window, a private D-Bus session bus (MPRIS is only seen there), a
# private configuration and a private runtime folder. The music and
# video folders are test folders with media made here by ffmpeg – none of
# the user's files. There is no sound: the private runtime folder has no
# PipeWire or PulseAudio socket.
#
#   apps/mediaplayer/tests/run.sh [rebreeze-mediaplayer of the test build] [folder for screenshots]
#
#   REBREEZE_TEST_SCHEME=light|dark   colour scheme (default: a copy of the user's)
set -u
APP=${1:-${XDG_CACHE_HOME:-$HOME/.cache}/rebreeze/mediaplayer-test-build/rebreeze-mediaplayer}
# only a test build (cmake -DREBREEZE_TEST_HOOKS=ON, tools/build.sh) obeys
# the test switches; a normal or installed program ignores them
if ! "$APP" --has-test-hooks >/dev/null 2>&1; then
    echo "$APP is no test build (or missing): its test switches are compiled out. Use the test build, ~/.cache/rebreeze/mediaplayer-test-build (tools/build.sh: rebreeze_test_build)." >&2
    exit 2
fi
SHOTS=${2:-}
HERE=$(cd "$(dirname "$0")" && pwd)
REPO=$(cd "$HERE/../../.." && pwd)
QML="$HERE/pages.qml"
TMP=$(mktemp -d)
# SAFETY: a private D-Bus session can start its own xdg-document-portal,
# which mounts a live view of the user's real files at
# $XDG_RUNTIME_DIR/doc; deleting through that view deletes the real files.
# A plain file "doc" keeps the portal from mounting there, and the clean-up
# never crosses into another file system (rm --one-file-system), after
# unmounting anything that got mounted anyway.
cleanup() {
    for p in $(pgrep -u "$(id -u)"); do
        [ "$p" != $$ ] && (tr '\0' '\n' <"/proc/$p/environ") 2>/dev/null | grep -qxF "XDG_RUNTIME_DIR=$TMP/runtime" && kill "$p" 2>/dev/null
    done
    fusermount3 -u -z "$TMP/runtime/doc" 2>/dev/null
    # never through a mount into the user's files
    if findmnt -rn -o TARGET | grep -q "^$TMP/"; then
        echo "WARNING: a mount is left below $TMP – not removed" >&2
        return
    fi
    rm -rf --one-file-system "$TMP"
}
trap cleanup EXIT
mkdir -p "$TMP/config" "$TMP/cache" "$TMP/state" "$TMP/data" "$TMP/runtime"
chmod 700 "$TMP/runtime"
: >"$TMP/runtime/doc"   # see SAFETY above

case "${REBREEZE_TEST_SCHEME:-}" in
    light) cp "$REPO/colors/ReBreezePetrolLight.colors" "$TMP/config/kdeglobals" ;;
    dark)  cp "$REPO/colors/ReBreezePetrol.colors" "$TMP/config/kdeglobals" ;;
    *)     [ -f "$HOME/.config/kdeglobals" ] && cp "$HOME/.config/kdeglobals" "$TMP/config/" ;;
esac

# the translation of the build (REBREEZE_TEST_LANGUAGE=de), in the private data folder
MO="$(dirname "$APP")/rebreeze-mediaplayer.mo"
[ -f "$MO" ] && mkdir -p "$TMP/data/locale/de/LC_MESSAGES" && cp "$MO" "$TMP/data/locale/de/LC_MESSAGES/"

# ---- test media ---------------------------------------------------------
M="$TMP/media"
mkdir -p "$M/Music/Testband - Erstes Album" "$M/Music/Andere" "$M/Videos" "$M/Dropped" "$M/Extra"
ff() { ffmpeg -hide_banner -loglevel error -y "$@" </dev/null; }
ff -f lavfi -i "gradients=s=300x300:c0=0xe0603a:c1=0x3a60e0:x0=0:y0=0:x1=300:y1=300:seed=1" -frames:v 1 "$TMP/cover.png"
song() { # file seconds frequency title artist album track [cover]
    local out=$1 d=$2 f=$3 title=$4 artist=$5 album=$6 track=$7 cover=${8:-}
    if [ -n "$cover" ]; then
        ff -f lavfi -i "sine=f=$f:d=$d" -i "$cover" -map 0 -map 1 -c:v png -disposition:v attached_pic \
           -metadata title="$title" -metadata artist="$artist" -metadata album="$album" -metadata track="$track" -metadata date=2024 "$out"
    else
        ff -f lavfi -i "sine=f=$f:d=$d" -metadata title="$title" -metadata artist="$artist" -metadata album="$album" -metadata track="$track" "$out"
    fi
}
song "$M/Music/Testband - Erstes Album/01 Morgen.flac" 4 440 "Morgen" "Testband" "Erstes Album" 1 "$TMP/cover.png"
song "$M/Music/Testband - Erstes Album/02 Mittag.flac" 4 523 "Mittag" "Testband" "Erstes Album" 2 "$TMP/cover.png"
song "$M/Music/Andere/Abend.ogg" 3 392 "Abend" "Zweite Gruppe" "Einzeln" 1
song "$M/Dropped/Fallengelassen.mp3" 6 349 "Fallengelassen" "Testband" "Lose" 1
song "$M/Extra/Kommandozeile.opus" 30 262 "Kommandozeile" "Testband" "Lose" 2
ff -f lavfi -i "testsrc2=s=640x360:d=6:r=25" -f lavfi -i "sine=f=330:d=6" -c:v libvpx-vp9 -b:v 400k -c:a libopus -shortest "$M/Videos/Testbild.webm"
ff -f lavfi -i "smptebars=s=640x360:d=4:r=25" -f lavfi -i "sine=f=660:d=4" -c:v libx264 -pix_fmt yuv420p -c:a aac -shortest "$M/Videos/Farbbalken.mp4"
# not media: must be left out
echo "no music" >"$M/Music/Andere/liesmich.txt"
cat >"$TMP/config/user-dirs.dirs" <<EOF
XDG_MUSIC_DIR="$M/Music"
XDG_VIDEOS_DIR="$M/Videos"
EOF

# a test wallpaper where Plasma names it: the window draws it blurred (Mica)
ff -f lavfi -i "gradients=s=1280x800:c0=0x2a9d8f:c1=0xe76f51:nb_colors=2:seed=2" -frames:v 1 "$TMP/wallpaper.png"
cat >"$TMP/config/plasma-org.kde.plasma.desktop-appletsrc" <<EOF
[Containments][1]
activityId=
lastScreen=0
plugin=org.kde.desktopcontainment
wallpaperplugin=org.kde.image

[Containments][1][Wallpaper][org.kde.image][General]
Image=file://$TMP/wallpaper.png
EOF

export XDG_RUNTIME_DIR="$TMP/runtime"
unset DBUS_SESSION_BUS_ADDRESS PULSE_SERVER PIPEWIRE_REMOTE

export WAYLAND_DISPLAY=rbtest-mp QT_QPA_PLATFORM=wayland
ulimit -c 0
dbus-run-session -- bash -c '
    export XDG_CONFIG_HOME="$1/config" XDG_CACHE_HOME="$1/cache" XDG_STATE_HOME="$1/state" XDG_DATA_HOME="$1/data"
    export XDG_CURRENT_DESKTOP=KDE
    # a test home; the real one still provides the icon themes
    export XDG_DATA_DIRS="$HOME/.local/share:${XDG_DATA_DIRS:-/usr/local/share:/usr/share}"
    mkdir -p "$1/home"; export HOME="$1/home"
    kwin_wayland --virtual --width 1280 --height 800 --socket rbtest-mp --no-lockscreen >"$1/kwin.log" 2>&1 &
    K=$!
    sleep 3
    cd "$1/media/Extra"
    QT_LOGGING_RULES="${REBREEZE_TEST_LOGGING:-}" LANGUAGE=${REBREEZE_TEST_LANGUAGE:-en} QT_FORCE_STDERR_LOGGING=1 WAYLAND_DISPLAY=rbtest-mp QT_QPA_PLATFORM=wayland \
        REBREEZE_MEDIAPLAYER_TEST="$2" REBREEZE_MEDIAPLAYER_SHOTS="$4" REBREEZE_MEDIAPLAYER_MEDIA="$1/media" \
        timeout ${REBREEZE_TEST_TIMEOUT:-90} "$3" Kommandozeile.opus >"$1/app.log" 2>&1
    echo $? >"$1/status"
    for p in $(pgrep -u "$(id -u)"); do
        [ "$p" = $$ ] || [ "$p" = "$K" ] && continue
        tr "\0" "\n" <"/proc/$p/environ" 2>/dev/null | grep -qxF "DBUS_SESSION_BUS_ADDRESS=$DBUS_SESSION_BUS_ADDRESS" && kill "$p" 2>/dev/null
    done
    sleep 1
    kill $K; sleep 1; kill -9 $K 2>/dev/null
' _ "$TMP" "$QML" "$APP" "$SHOTS" </dev/null >/dev/null 2>&1

grep -E "PASS|FAIL|RESULT|SHOT" "$TMP/app.log" | sed -E 's/^.*(PASS|FAIL|RESULT|SHOT)/\1/'
grep -E "qrc:|TypeError|ReferenceError|file:|media error" "$TMP/app.log" | grep -v /usr/ | sort -u | head -30
[ -n "${REBREEZE_TEST_LOG:-}" ] && cp "$TMP/app.log" "$REBREEZE_TEST_LOG"
# the user's real document portal must still be there
if [ -d "/run/user/$(id -u)/doc" ] && ! findmnt "/run/user/$(id -u)/doc" >/dev/null 2>&1; then
    echo "WARNING: the document portal at /run/user/$(id -u)/doc is not mounted any more" >&2
fi
exit "$(cat "$TMP/status")"
