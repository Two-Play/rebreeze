#!/bin/bash
# Runs tests/pages.qml in a throw-away session: a nested KWin without its
# own window, a private D-Bus session bus, a private configuration, data
# and runtime folder, and a test home whose shell prompt shows no real
# user or computer name.
#
#   apps/terminal/tests/run.sh [rebreeze-terminal of the test build] [folder for screenshots]
#
#   REBREEZE_TEST_SCHEME=light   the light colour scheme (default: dark)
#   REBREEZE_TEST_LANGUAGE=de    the German translation
#   REBREEZE_TEST_GLASS=off      a solid window (default: see-through with
#                                Mica over a test wallpaper)
#
# The app sees a test user (fakepasswd.so from the build folder, LD_PRELOAD):
# name "test", this test home, login shell /bin/fish (or /bin/sh).
set -u
APP=${1:-${XDG_CACHE_HOME:-$HOME/.cache}/rebreeze/terminal-test-build/rebreeze-terminal}
# only a test build (cmake -DREBREEZE_TEST_HOOKS=ON, tools/build.sh) obeys
# the test switches; a normal or installed program ignores them
if ! "$APP" --has-test-hooks >/dev/null 2>&1; then
    echo "$APP is no test build (or missing): its test switches are compiled out. Use the test build, ~/.cache/rebreeze/terminal-test-build (tools/build.sh: rebreeze_test_build)." >&2
    exit 2
fi
SHOTS=${2:-}
HERE=$(cd "$(dirname "$0")" && pwd)
REPO=$(cd "$HERE/../../.." && pwd)
QML="$HERE/pages.qml"
[ -n "$SHOTS" ] && mkdir -p "$SHOTS" && SHOTS=$(cd "$SHOTS" && pwd)

TMP=$(mktemp -d)
mkdir -p "$TMP/config" "$TMP/cache" "$TMP/state" "$TMP/data" "$TMP/home" "$TMP/runtime"
chmod 700 "$TMP/runtime"
# a plain file where the document portal would mount the user's files
: >"$TMP/runtime/doc"
cleanup() {
    # services the private bus started stay behind: end those with this test's runtime folder
    for p in $(pgrep -u "$(id -u)"); do
        [ "$p" != $$ ] && (tr '\0' '\n' <"/proc/$p/environ") 2>/dev/null | grep -qxF "XDG_RUNTIME_DIR=$TMP/runtime" && kill "$p" 2>/dev/null
    done
    fusermount3 -u -z "$TMP/runtime/doc" 2>/dev/null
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
# see-through unless asked (the shared ReBreeze glass setting), over a
# test wallpaper where Plasma names it: the window draws it blurred (Mica)
if [ "${REBREEZE_TEST_GLASS:-on}" = on ]; then
    printf '[Glass]\nTransparency=true\nBlur=true\n' >"$TMP/config/rebreezerc"
else
    printf '[Glass]\nTransparency=false\n' >"$TMP/config/rebreezerc"
fi
magick -size 1280x800 gradient:'#2a9d8f-#e76f51' "$TMP/wallpaper.png"
printf '[Containments][1]\nactivityId=\nlastScreen=0\nplugin=org.kde.desktopcontainment\nwallpaperplugin=org.kde.image\n\n[Containments][1][Wallpaper][org.kde.image][General]\nImage=file://%s\n' \
    "$TMP/wallpaper.png" >"$TMP/config/plasma-org.kde.plasma.desktop-appletsrc"
# the test user's login shell, with a neutral prompt
LOGIN_SHELL=/bin/sh
[ -x /bin/fish ] && LOGIN_SHELL=/bin/fish
mkdir -p "$TMP/config/fish"
printf 'set -g fish_greeting\nfunction fish_prompt; printf "test@rebreeze> "; end\n' >"$TMP/config/fish/config.fish"
printf "PS1='test@rebreeze\\$ '\n" >"$TMP/home/.shrc"
FAKE="$(dirname "$APP")/fakepasswd.so"
[ -f "$FAKE" ] || FAKE=
# the shell the user chose (it wins over the default), with a neutral prompt
printf '[General]\nShell=/bin/bash\nCursorBlink=false\n' >"$TMP/config/rebreeze-terminalrc"
cat >"$TMP/home/.bashrc" <<'EOF'
PROMPT_COMMAND=
PS1='\[\e[32m\]test@rebreeze\[\e[0m\]:\[\e[34m\]\w\[\e[0m\]\$ '
export LS_COLORS='di=1;34:ex=1;32:*.log=31:*.png=35'
EOF
# a folder to look at
D="$TMP/home/Projekte"
mkdir -p "$D/docs" "$D/bilder"
echo '# Projekt' >"$D/README.md"
printf '#!/bin/sh\necho hallo\n' >"$D/build.sh"; chmod +x "$D/build.sh"
echo 'Fehler in Zeile 3' >"$D/fehler.log"
: >"$D/bilder/logo.png"
# the translation from the build folder, if the app comes from there
MO="$(dirname "$APP")/rebreeze-terminal.mo"
if [ -f "$MO" ]; then
    mkdir -p "$TMP/data/locale/de/LC_MESSAGES"
    cp "$MO" "$TMP/data/locale/de/LC_MESSAGES/"
fi

export XDG_RUNTIME_DIR="$TMP/runtime"
unset DBUS_SESSION_BUS_ADDRESS

dbus-run-session -- bash -c '
    export XDG_CONFIG_HOME="$1/config" XDG_CACHE_HOME="$1/cache" XDG_STATE_HOME="$1/state"
    # own data home, the real one still provides icon themes
    export XDG_DATA_HOME="$1/data" XDG_DATA_DIRS="$HOME/.local/share:${XDG_DATA_DIRS:-/usr/local/share:/usr/share}"
    export XDG_CURRENT_DESKTOP=KDE
    export HOME="$1/home" USER=test LOGNAME=test SHELL=/bin/bash HISTFILE=/dev/null
    cd "$HOME"
    kwin_wayland --virtual --width 1280 --height 800 --socket rbtest-term --no-lockscreen >"$1/kwin.log" 2>&1 &
    K=$!
    sleep 3
    L=${REBREEZE_TEST_LANGUAGE:-en}; [ "$L" = de ] && LANG=de_DE.UTF-8 || LANG=en_US.UTF-8
    [ -n "$5" ] && export LD_PRELOAD="$5" REBREEZE_TEST_LOGIN_SHELL="$6" REBREEZE_TEST_FAKE_PASSWD=1
    export ENV="$HOME/.shrc"
    LANGUAGE=$L LANG=$LANG QT_FORCE_STDERR_LOGGING=1 WAYLAND_DISPLAY=rbtest-term QT_QPA_PLATFORM=wayland \
        REBREEZE_TERMINAL_TEST="$2" REBREEZE_TERMINAL_SHOTS="$4" timeout ${REBREEZE_TEST_TIMEOUT:-180} "$3" >"$1/app.log" 2>&1
    echo $? >"$1/status"
    kill $K; sleep 1; kill -9 $K 2>/dev/null
' _ "$TMP" "$QML" "$APP" "$SHOTS" "$FAKE" "$LOGIN_SHELL" </dev/null >/dev/null 2>&1

grep -E "PASS|FAIL|RESULT|SHOT" "$TMP/app.log" | sed -E 's/^.*(PASS|FAIL|RESULT|SHOT)/\1/'
grep -E "qrc:|TypeError|ReferenceError|file:" "$TMP/app.log" | grep -v /usr/ | sort -u | head -30
[ -n "${REBREEZE_TEST_LOG:-}" ] && cp "$TMP/app.log" "$REBREEZE_TEST_LOG"
STATUS=$(cat "$TMP/status" 2>/dev/null || echo 1)
# the real document portal must still be mounted (a private bus must not have taken it over)
if [ -d "/run/user/$(id -u)/doc" ] && ! findmnt -t fuse.portal "/run/user/$(id -u)/doc" >/dev/null 2>&1; then
    echo "WARNING: /run/user/$(id -u)/doc is no longer a fuse.portal mount: systemctl --user restart xdg-document-portal.service" >&2
    STATUS=1
fi
exit "$STATUS"
