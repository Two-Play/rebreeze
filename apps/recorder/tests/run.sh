#!/bin/bash
# Runs tests/pages.qml in a throw-away session: a nested KWin without its
# own window, a private D-Bus session bus, private configuration, data,
# cache and runtime folders (with a plain file "doc", so no document portal
# can mount the user's files there), a test home with its own trash, and a
# sound server of its own: PipeWire, WirePlumber with every hardware
# monitor off (no real microphone or speaker can show up), a virtual
# microphone "Test microphone" fed with a generated tone (tests/feed.py),
# and a null speaker. A stand-in for whisper.cpp (tests/whisper-cli) with
# an empty test model makes the transcript visible.
#
#   apps/recorder/tests/run.sh [rebreeze-recorder of the test build] [folder for screenshots]
#
#   REBREEZE_TEST_SCHEME=light   the light colour scheme (default: dark)
#   REBREEZE_TEST_LANGUAGE=de    the German translation
#   REBREEZE_TEST_GLASS=off      a solid window (default: see-through)
set -u
APP=${1:-${XDG_CACHE_HOME:-$HOME/.cache}/rebreeze/recorder-test-build/rebreeze-recorder}
# only a test build (cmake -DREBREEZE_TEST_HOOKS=ON, tools/build.sh) obeys
# the test switches; a normal or installed program ignores them
if ! "$APP" --has-test-hooks >/dev/null 2>&1; then
    echo "$APP is no test build (or missing): its test switches are compiled out. Use the test build, ~/.cache/rebreeze/recorder-test-build (tools/build.sh: rebreeze_test_build)." >&2
    exit 2
fi
SHOTS=${2:-}
HERE=$(cd "$(dirname "$0")" && pwd)
REPO=$(cd "$HERE/../../.." && pwd)
QML="$HERE/pages.qml"
[ -n "$SHOTS" ] && mkdir -p "$SHOTS" && SHOTS=$(cd "$SHOTS" && pwd)

# short: some services cannot make sockets under long paths
TMP=$(mktemp -d /tmp/rbrec.XXXXXX)
mkdir -p "$TMP/config/wireplumber/wireplumber.conf.d" "$TMP/cache" "$TMP/state" "$TMP/data" "$TMP/home" "$TMP/runtime" "$TMP/bin"
chmod 700 "$TMP/runtime"
# plain files where the document portal and gvfs would mount
: >"$TMP/runtime/doc"
: >"$TMP/runtime/gvfs"
cleanup() {
    # the session's own processes only: those with this runtime folder
    for pid in $(pgrep -u "$(id -u)" 2>/dev/null); do
        if { tr '\0' '\n' <"/proc/$pid/environ"; } 2>/dev/null | grep -qx "XDG_RUNTIME_DIR=$TMP/runtime"; then
            kill "$pid" 2>/dev/null
        fi
    done
    sleep 0.3
    fusermount3 -u -z "$TMP/runtime/doc" 2>/dev/null
    # never through a mount into the user's files
    if findmnt -rn -o TARGET | grep -q "^$TMP/"; then
        echo "WARNING: a mount is left below $TMP – not removed" >&2
        return
    fi
    rm -rf --one-file-system "$TMP"
}
trap cleanup EXIT

# the colours of a ReBreeze scheme, the icon theme of the user
if [ "${REBREEZE_TEST_SCHEME:-dark}" = light ]; then
    cp "$REPO/colors/ReBreezeEisblauLight.colors" "$TMP/config/kdeglobals"
else
    cp "$REPO/colors/ReBreezeEisblau.colors" "$TMP/config/kdeglobals"
fi
ICONS=$(sed -n '/^\[Icons\]/,/^\[/s/^Theme=//p' "$HOME/.config/kdeglobals" 2>/dev/null | head -1)
printf '\n[Icons]\nTheme=%s\n' "${ICONS:-breeze}" >>"$TMP/config/kdeglobals"
if [ "${REBREEZE_TEST_GLASS:-on}" = on ]; then
    printf '[Glass]\nTransparency=true\nBlur=true\n' >"$TMP/config/rebreezerc"
else
    printf '[Glass]\nTransparency=false\n' >"$TMP/config/rebreezerc"
fi
magick -size 1280x800 gradient:'#3a6ea5-#c06c84' "$TMP/wallpaper.png"
printf '[Containments][1]\nactivityId=\nlastScreen=0\nplugin=org.kde.desktopcontainment\nwallpaperplugin=org.kde.image\n\n[Containments][1][Wallpaper][org.kde.image][General]\nImage=file://%s\n' \
    "$TMP/wallpaper.png" >"$TMP/config/plasma-org.kde.plasma.desktop-appletsrc"
# the translation from the build folder, if the app comes from there
MO="$(dirname "$APP")/rebreeze-recorder.mo"
if [ -f "$MO" ]; then
    mkdir -p "$TMP/data/locale/de/LC_MESSAGES"
    cp "$MO" "$TMP/data/locale/de/LC_MESSAGES/"
fi

# no hardware for the test sound server: no ALSA, Bluetooth or cameras
cat >"$TMP/config/wireplumber/wireplumber.conf.d/50-test.conf" <<'CONF'
wireplumber.profiles = {
  main = {
    monitor.alsa = disabled
    monitor.alsa-midi = disabled
    monitor.bluez = disabled
    monitor.bluez.midi = disabled
    monitor.v4l2 = disabled
    monitor.libcamera = disabled
  }
}
CONF

# recordings already there: made here, from generated tones
mkdir -p "$TMP/home/Recordings"
ffmpeg -v error -f lavfi -i "sine=frequency=220:duration=12,volume='0.3+0.25*sin(2*PI*0.5*t)':eval=frame" -ac 1 -ar 44100 "$TMP/home/Recordings/Interview.wav"
ffmpeg -v error -f lavfi -i "sine=frequency=440:duration=4" -ac 1 -c:a libopus -b:a 48k "$TMP/home/Recordings/Shopping list.ogg"
ffmpeg -v error -f lavfi -i "sine=frequency=660:duration=6" -ac 1 -c:a flac "$TMP/home/Recordings/Lecture.flac"
touch -d '2026-12-01 09:30' "$TMP/home/Recordings/Lecture.flac"
touch -d '2026-12-15 18:05' "$TMP/home/Recordings/Shopping list.ogg"

# the stand-in for whisper.cpp and its (empty) test model
cp "$HERE/whisper-cli" "$TMP/bin/whisper-cli"
mkdir -p "$TMP/data/whisper.cpp/models"
printf 'test model\n' >"$TMP/data/whisper.cpp/models/ggml-test.bin"
echo tone >"$TMP/feed"

export XDG_RUNTIME_DIR="$TMP/runtime"
unset DBUS_SESSION_BUS_ADDRESS PIPEWIRE_REMOTE PULSE_SERVER PULSE_RUNTIME_PATH

dbus-run-session -- bash -c '
    export XDG_CONFIG_HOME="$1/config" XDG_CACHE_HOME="$1/cache" XDG_STATE_HOME="$1/state"
    # own data home, the real one still provides icon themes
    export XDG_DATA_HOME="$1/data" XDG_DATA_DIRS="$HOME/.local/share:${XDG_DATA_DIRS:-/usr/local/share:/usr/share}"
    export XDG_CURRENT_DESKTOP=KDE GIO_USE_VFS=local GVFS_DISABLE_FUSE=1
    export HOME="$1/home" USER=test LOGNAME=test PATH="$1/bin:$PATH"
    cd "$HOME"
    # the sound server of this session
    pipewire >"$1/pipewire.log" 2>&1 &
    sleep 0.5
    wireplumber >"$1/wireplumber.log" 2>&1 &
    pipewire-pulse >"$1/pipewire-pulse.log" 2>&1 &
    sleep 1.5
    pw-cli create-node adapter "{ factory.name=support.null-audio-sink node.name=test-mic node.description=\"Test microphone\" media.class=Audio/Source/Virtual object.linger=true audio.position=[MONO] }" >/dev/null
    pw-cli create-node adapter "{ factory.name=support.null-audio-sink node.name=test-speaker node.description=\"Test speaker\" media.class=Audio/Sink object.linger=true audio.position=[FL,FR] }" >/dev/null
    sleep 0.5
    # linked by hand: the session manager would send a playback stream to
    # its role loopbacks instead of into the virtual microphone
    "$5/feed.py" "$1/feed" 2>"$1/feedpy.log" | pw-cat --playback --raw --format s16 --rate 16000 --channels 1 \
        -P "{ node.name = test-feed node.autoconnect = false }" - >"$1/feed.log" 2>&1 &
    for i in 1 2 3 4 5 6 7 8 9 10; do pw-link test-feed test-mic >>"$1/feed.log" 2>&1 && break; sleep 0.3; done
    pw-link -l >>"$1/feed.log" 2>&1
    pactl set-default-source test-mic 2>/dev/null
    pactl set-default-sink test-speaker 2>/dev/null
    pw-dump | grep -c "alsa_" >"$1/hardware"

    kwin_wayland --virtual --width 1280 --height 800 --socket rbtest-recorder --no-lockscreen >"$1/kwin.log" 2>&1 &
    K=$!
    sleep 3
    L=${REBREEZE_TEST_LANGUAGE:-en}; [ "$L" = de ] && LANG=de_DE.UTF-8 || LANG=en_US.UTF-8
    LANGUAGE=$L LANG=$LANG LC_ALL=$LANG QT_FORCE_STDERR_LOGGING=1 WAYLAND_DISPLAY=rbtest-recorder QT_QPA_PLATFORM=wayland \
        REBREEZE_RECORDER_TEST="$2" REBREEZE_RECORDER_SHOTS="$4" REBREEZE_TEST_FEED="$1/feed" REBREEZE_TEST_ROOT="$1" \
        timeout ${REBREEZE_TEST_TIMEOUT:-600} "$3" >"$1/app.log" 2>&1
    echo $? >"$1/status"
    echo quit >"$1/feed"
    kill $K; sleep 1; kill -9 $K 2>/dev/null
    kill $(jobs -p) 2>/dev/null
' _ "$TMP" "$QML" "$APP" "$SHOTS" "$HERE" </dev/null >/dev/null 2>&1

if [ "$(cat "$TMP/hardware" 2>/dev/null)" != 0 ]; then
    echo "FAIL the test sound server saw sound hardware"
    echo 1 >"$TMP/status"
fi
grep -E "PASS|FAIL|RESULT|SHOT" "$TMP/app.log" | sed -E 's/^.*(PASS|FAIL|RESULT|SHOT)/\1/'
grep -E "qrc:|TypeError|ReferenceError|file:" "$TMP/app.log" | grep -v /usr/ | sort -u | head -30
if [ -n "${REBREEZE_TEST_LOG:-}" ]; then
    cp "$TMP/app.log" "$REBREEZE_TEST_LOG"
    # the test sound server's logs beside it
    for f in feed feedpy pipewire wireplumber pipewire-pulse; do cp "$TMP/$f.log" "$REBREEZE_TEST_LOG.$f" 2>/dev/null; done
fi
# the user's real document portal must still be there
if [ -d "/run/user/$(id -u)/doc" ] && ! findmnt "/run/user/$(id -u)/doc" >/dev/null 2>&1; then
    echo "WARNING: the document portal at /run/user/$(id -u)/doc is not mounted any more" >&2
fi
exit "$(cat "$TMP/status" 2>/dev/null || echo 1)"
