#!/bin/bash
# Tries the ReBreeze lock screen without locking anything: Plasma's greeter
# (kscreenlocker_greet) in its testing mode, where it is an ordinary window,
# in a throw-away session: a nested KWin without a window of its own, a
# private D-Bus session bus, private configuration, data, cache and runtime
# folders, no system bus.
#
# The greeter always talks to PAM, also in testing mode. So it runs in a
# sandbox (bwrap) that shows it another /etc/passwd and another /etc/pam.d:
# the user is "tester" (Test User), and the PAM services "kde",
# "kde-fingerprint" and "kde-smartcard" are test stacks made here that
# compare with a test password. The real account, the real PAM
# configuration, faillock and the fingerprint service are never asked; no
# real password is typed anywhere.
#
#   shell/org.kde.rebreeze.lockscreen/tests/run.sh [folder for screenshots]
#
# REBREEZE_TEST_ONLY="main-dark broken"   only these runs (names: see RUNS)
# REBREEZE_TEST_KEEP=1                     keep the folder with the logs
set -u
SHOTS=${1:-}
HERE=$(cd "$(dirname "$0")" && pwd)
PKG=$(cd "$HERE/.." && pwd)
REPO=$(cd "$PKG/../.." && pwd)
ID=org.kde.rebreeze.lockscreen
GREETER=${REBREEZE_GREETER:-/usr/libexec/kscreenlocker_greet}
PASSWORD=rebreeze-test-password      # of the test user, in the test PAM stack only
for tool in bwrap kwin_wayland dbus-run-session python3 "$GREETER"; do
    command -v "$tool" >/dev/null 2>&1 || { echo "missing: $tool" >&2; exit 2; }
done
[ -n "$SHOTS" ] && { mkdir -p "$SHOTS"; SHOTS=$(cd "$SHOTS" && pwd); }

TMP=$(mktemp -d)
# SAFETY (CLAUDE.md): a private D-Bus session can start its own
# xdg-document-portal, which mounts a live view of the user's real files at
# $XDG_RUNTIME_DIR/doc; deleting through that view deletes the real files.
# A plain file "doc" keeps the portal from mounting there, and the clean-up
# never crosses into another file system, after unmounting anything that
# got mounted anyway.
mkdir -p "$TMP/runtime"; chmod 700 "$TMP/runtime"
: >"$TMP/runtime/doc"
export XDG_RUNTIME_DIR="$TMP/runtime"
unset DBUS_SESSION_BUS_ADDRESS
cleanup() {
    # what the private bus or the greeter started stays behind: end those
    # with this test's runtime folder, nothing else
    for p in $(pgrep -u "$(id -u)"); do
        [ "$p" != $$ ] && (tr '\0' '\n' <"/proc/$p/environ") 2>/dev/null | grep -qxF "XDG_RUNTIME_DIR=$TMP/runtime" && kill "$p" 2>/dev/null
    done
    fusermount3 -u -z "$TMP/runtime/doc" 2>/dev/null
    if [ -n "${REBREEZE_TEST_KEEP:-}" ]; then
        echo "kept: $TMP"
    else
        rm -rf --one-file-system "$TMP"
    fi
}
trap cleanup EXIT

mkdir -p "$TMP/config" "$TMP/cache" "$TMP/state" "$TMP/data" "$TMP/home/tester" "$TMP/pam" "$TMP/pam.d" "$TMP/shots"
export XDG_CONFIG_HOME="$TMP/config" XDG_CACHE_HOME="$TMP/cache" XDG_STATE_HOME="$TMP/state" XDG_DATA_HOME="$TMP/data"
export XDG_CURRENT_DESKTOP=KDE
# never the real system bus (logind, fprintd, UPower live there)
export DBUS_SYSTEM_BUS_ADDRESS="unix:path=$TMP/no-system-bus"
# set before the private bus starts: services it starts on demand must find
# the nested KWin, not the real session
export WAYLAND_DISPLAY=rbtest-lock QT_QPA_PLATFORM=wayland
ulimit -c 0

# ---- Test user, test picture, test wallpaper --------------------------------
printf 'root:x:0:0:root:/root:/sbin/nologin\ntester:x:%s:%s:Test User:%s:/bin/bash\n' \
    "$(id -u)" "$(id -g)" "$TMP/home/tester" >"$TMP/passwd"
python3 -I - "$TMP/wallpaper.png" "$TMP/home/tester/.face.icon" <<'PY'
import struct, sys, zlib, math
def png(path, w, h, pixel):
    rows = b''.join(b'\0' + bytes(c for x in range(w) for c in pixel(x, y)) for y in range(h))
    def chunk(kind, data):
        return struct.pack('>I', len(data)) + kind + data + struct.pack('>I', zlib.crc32(kind + data))
    open(path, 'wb').write(b'\x89PNG\r\n\x1a\n' + chunk(b'IHDR', struct.pack('>IIBBBBB', w, h, 8, 2, 0, 0, 0))
                           + chunk(b'IDAT', zlib.compress(rows, 6)) + chunk(b'IEND', b''))
# wallpaper: dusk gradient with hills and a bright sun (bright and dark areas for the contrast)
W, H = 960, 540
def wall(x, y):
    t = y / H
    r, g, b = 40 + 190 * t, 70 + 90 * t, 150 - 60 * t
    d = math.hypot(x - W * 0.7, y - H * 0.42)
    if d < 46: r, g, b = 255, 236, 190
    elif d < 110: k = (110 - d) / 64; r += (255 - r) * k * 0.5; g += (220 - g) * k * 0.5
    hill = H * 0.72 + 40 * math.sin(x / 90.0) + 22 * math.sin(x / 37.0 + 1)
    if y > hill: r, g, b = 28, 40, 52
    hill2 = H * 0.82 + 30 * math.sin(x / 140.0 + 2)
    if y > hill2: r, g, b = 16, 22, 30
    return (int(max(0, min(255, r))), int(max(0, min(255, g))), int(max(0, min(255, b))))
png(sys.argv[1], W, H, wall)
# picture of the test user: a simple figure on teal
def face(x, y):
    if math.hypot(x - 64, y - 50) < 22 or (math.hypot(x - 64, y - 132) < 52 and y < 128): return (236, 240, 242)
    return (38, 132, 124)
png(sys.argv[2], 128, 128, face)
PY
cat >"$TMP/config/kscreenlockerrc" <<EOF
[Greeter]
WallpaperPlugin=org.kde.image

[Greeter][Wallpaper][org.kde.image][General]
Image=file://$TMP/wallpaper.png
EOF

# ---- Test PAM stacks ------------------------------------------------------------
# check.sh: the password comes on standard input (pam_exec expose_authtok)
cat >"$TMP/pam/check.sh" <<EOF
#!/bin/bash
read -r -d '' typed
[ "\$typed" = "$PASSWORD" ] && exit 0
n=\$(( \$(cat "$TMP/pam/failures" 2>/dev/null || echo 0) + 1 ))
echo \$n >"$TMP/pam/failures"
# like pam_faillock: its words reach the lock screen through PAM
[ -f "$TMP/pam/lock-after-two" ] && [ \$n -ge 2 ] && echo "The account is locked due to \$n failed logins. (1 minute left to unlock)"
exit 1
EOF
# finger.sh: "the finger is on the reader" when the file exists
cat >"$TMP/pam/finger.sh" <<EOF
#!/bin/bash
for _ in \$(seq 150); do [ -f "$TMP/pam/finger" ] && exit 0; sleep 0.2; done
exit 1
EOF
chmod +x "$TMP/pam/check.sh" "$TMP/pam/finger.sh"
pam_stacks() {      # normal | attempts | finger | nopassword
    rm -f "$TMP/pam/failures" "$TMP/pam/finger" "$TMP/pam/lock-after-two" "$TMP"/pam.d/*
    local delay=300000
    [ "$1" = attempts ] && { delay=5000000; : >"$TMP/pam/lock-after-two"; }
    if [ "$1" = nopassword ]; then
        printf 'auth required pam_permit.so\naccount required pam_permit.so\n' >"$TMP/pam.d/kde"
    else
        printf 'auth optional pam_faildelay.so delay=%s\nauth requisite pam_exec.so expose_authtok quiet stdout %s\naccount required pam_permit.so\n' \
            "$delay" "$TMP/pam/check.sh" >"$TMP/pam.d/kde"
    fi
    printf 'auth required pam_deny.so\naccount required pam_deny.so\n' >"$TMP/pam.d/other"
    cp "$TMP/pam.d/other" "$TMP/pam.d/kde-smartcard"
    if [ "$1" = finger ]; then
        printf 'auth optional pam_echo.so Put your finger on the test reader\nauth required pam_exec.so quiet %s\naccount required pam_permit.so\n' \
            "$TMP/pam/finger.sh" >"$TMP/pam.d/kde-fingerprint"
    else
        cp "$TMP/pam.d/other" "$TMP/pam.d/kde-fingerprint"
        # as on a computer without a reader: the real module, which cannot
        # reach the fingerprint service here (no system bus) and says so
        [ "$READER" = none ] && printf 'auth required pam_fprintd.so\naccount required pam_deny.so\n' >"$TMP/pam.d/kde-fingerprint"
    fi
}

# ---- The package under test ---------------------------------------------------
# a copy in the private data folder, found by its name like an installed one
package() {         # test | pristine | broken | brokenpart | mismatch | logout | brokenlogout
    local dir="$TMP/data/plasma/shells/$ID" ui
    rm -rf --one-file-system "$dir"
    mkdir -p "$dir"
    cp -r "$PKG/metadata.json" "$PKG/contents" "$dir/"
    ui="$dir/contents/lockscreen/LockUi.qml"
    case "$1" in
        pristine) ;;
        broken) echo 'this is not QML {' >>"$ui" ;;
        logout)
            cp "$HERE/LogoutDriver.qml" "$dir/contents/logout/"
            sed -i '$ s/^}$/    Loader { source: "LogoutDriver.qml" }\n}/' "$dir/contents/logout/Logout.qml"
            grep -q LogoutDriver.qml "$dir/contents/logout/Logout.qml" || { echo "could not add the test driver" >&2; exit 2; }
            ;;
        brokenlogout) echo 'this is not QML {' >>"$dir/contents/logout/Logout.qml" ;;
        mismatch) sed -i 's/typeof authenticator.respond === "function"/typeof authenticator.notThere === "function"/' "$dir/contents/lockscreen/LockScreen.qml" ;;
        *)  # the test driver: one Loader line before the last closing brace
            cp "$HERE/TestDriver.qml" "$dir/contents/lockscreen/"
            sed -i '$ s/^}$/    Loader { source: "TestDriver.qml" }\n}/' "$ui"
            grep -q TestDriver.qml "$ui" || { echo "could not add the test driver" >&2; exit 2; }
            [ "$1" = brokenpart ] && echo 'this is not QML {' >>"$dir/contents/lockscreen/parts/Sessions.qml"
            ;;
    esac
}
# German texts from the repository's .po
if command -v msgfmt >/dev/null 2>&1 && [ -f "$REPO/translations/de/LC_MESSAGES/rebreeze-lockscreen.po" ]; then
    mkdir -p "$TMP/data/locale/de/LC_MESSAGES"
    msgfmt -o "$TMP/data/locale/de/LC_MESSAGES/rebreeze-lockscreen.mo" "$REPO/translations/de/LC_MESSAGES/rebreeze-lockscreen.po"
fi

# ---- One run ---------------------------------------------------------------------
# name  scenario  colour scheme  size  scale  PAM  package  language  seconds
RUNS="
main-dark       main        ReBreezeEisblau        1280x720   1 normal     test       en 70
layout-light    layout      ReBreezeEisblauLight   1920x1080  2 normal     test       en 30
layout-small    layout      ReBreezeBernstein      1280x720   2 normal     test       de 30
attempts        attempts    ReBreezeEisblau        1280x720   1 attempts   test       en 60
fingerprint     finger      ReBreezeEisblau        1280x720   1 finger     test       en 40
no-password     nopassword  ReBreezeEisblau        1280x720   1 nopassword test       en 30
broken-part     softfail    ReBreezeEisblau        1280x720   1 normal     brokenpart en 30
pristine        -           ReBreezeEisblau        1280x720   1 normal     pristine   en 7
broken          -           ReBreezeEisblau        1280x720   1 normal     broken     en 7
mismatch        -           ReBreezeEisblau        1280x720   1 normal     mismatch   en 7
"
READER=unknown
for m in /usr/lib*/security/pam_fprintd.so /usr/lib/*/security/pam_fprintd.so; do [ -f "$m" ] && READER=none; done
STATUS=0
fail() { echo "FAIL $1"; STATUS=1; }
run() {
    local name=$1 scenario=$2 scheme=$3 size=$4 scale=$5 pam=$6 pkg=$7 lang=$8 seconds=$9
    echo "== $name ($scenario, $scheme, $size at ${scale}00 %, PAM $pam, package $pkg, $lang)"
    { cat "$REPO/colors/$scheme.colors"; printf '\n[General]\nColorScheme=%s\n' "$scheme"; } >"$TMP/config/kdeglobals"
    pam_stacks "$pam"
    package "$pkg"
    [ "$scenario" = - ] || cat >"$TMP/data/plasma/shells/$ID/contents/lockscreen/TestConfig.qml" <<EOF
import QtQuick
QtObject {
    readonly property string scenario: "$scenario"
    readonly property string variant: "$name"
    readonly property string shots: "$TMP/shots"
    readonly property string password: "$PASSWORD"
    readonly property string reader: "$READER"
}
EOF
    : >"$TMP/greeter.log"; rm -f "$TMP/status"
    # "the finger on the reader", once the driver asks for it
    if [ "$scenario" = finger ]; then
        ( for _ in $(seq 200); do grep -q "STEP finger" "$TMP/greeter.log" 2>/dev/null && { : >"$TMP/pam/finger"; break; }; sleep 0.2; done ) &
    fi
    dbus-run-session -- bash -c '
        kwin_wayland --virtual --width "$2" --height "$3" --socket rbtest-lock --no-lockscreen >"$1/kwin.log" 2>&1 &
        K=$!
        sleep 3
        # PLASMA_DEFAULT_SHELL: the way lockscreen.sh hands the package to the greeter
        HOME="$1/home/tester" USER=tester LOGNAME=tester LANGUAGE="$6" LC_ALL="$8" QT_SCALE_FACTOR="$5" QT_FORCE_STDERR_LOGGING=1 \
            PLASMA_DEFAULT_SHELL='"$ID"' QT_LOGGING_RULES="${REBREEZE_TEST_RULES:-kscreenlocker_greet.debug=false;}qml.debug=true" \
            timeout "$7" bwrap --dev-bind / / --ro-bind "$1/passwd" /etc/passwd --ro-bind "$1/pam.d" /etc/pam.d --die-with-parent \
            "$4" --testing >"$1/greeter.log" 2>&1
        echo $? >"$1/status"
        # the services first, then KWin: else they abort, and every crash is
        # reported to the real session
        for p in $(pgrep -u "$(id -u)"); do
            [ "$p" = $$ ] || [ "$p" = "$K" ] && continue
            tr "\0" "\n" <"/proc/$p/environ" 2>/dev/null | grep -qxF "DBUS_SESSION_BUS_ADDRESS=$DBUS_SESSION_BUS_ADDRESS" && kill "$p" 2>/dev/null
        done
        sleep 1
        kill $K; sleep 1; kill -9 $K 2>/dev/null
    ' _ "$TMP" "${size%x*}" "${size#*x}" "$GREETER" "$scale" "$lang" "$seconds" "$([ "$lang" = de ] && echo de_DE.UTF-8 || echo en_US.UTF-8)" </dev/null >/dev/null 2>&1
    wait
    local status log="$TMP/greeter.log"
    status=$(cat "$TMP/status" 2>/dev/null || echo none)
    [ -n "$SHOTS" ] && cp "$log" "$SHOTS/$name.log"
    grep -E "(PASS|FAIL|RESULT|INFO) " "$log" | sed -E 's/^.*(PASS|FAIL|RESULT|INFO) /\1 /'
    # warnings from our own files (Plasma's are not ours to fix)
    # (not where the test broke a file on purpose)
    case "$pkg" in broken*) ;; *)
        grep -E "$ID/contents/[^ ]*\.qml" "$log" | grep -v -E "(PASS|FAIL|RESULT|INFO|SHOT|STEP) " | sed 's/^/WARN /' | sort -u | head -20
        grep -q -E "WARN |$ID/contents/[^ ]*\.qml:[0-9]+" "$log" && grep -E "$ID/contents/[^ ]*\.qml:[0-9]+" "$log" | grep -q -v -E "(PASS|FAIL|RESULT|INFO|SHOT|STEP) " && fail "$name: warnings from the lock screen's own files" ;;
    esac
    grep -q "FAIL " "$log" && STATUS=1
    case "$pkg" in
        pristine)
            # the package as it is installed: loads, no fall-back, runs until stopped
            [ "$status" = 124 ] || fail "the greeter ended on its own (status $status)"
            grep -q "Locked at" "$log" || fail "the greeter did not come up"
            grep -q "falling back" "$log" && fail "the greeter fell back to another lock screen"
            grep -E "$ID/contents/[^ ]*\.qml" "$log" | grep -q . && fail "the lock screen's own files gave warnings"
            grep -q "falling back" "$log" || echo "PASS the package loads as it is, without warnings"
            ;;
        broken)
            # a QML error at load time: the greeter must show its built-in lock screen
            grep -q "Failed to load lockscreen QML, falling back to built-in locker" "$log" && echo "PASS broken QML: the greeter falls back to its built-in lock screen" \
                || fail "broken QML: no fall-back reported"
            grep -q "Terminating" "$log" && fail "broken QML: the greeter gave up"
            [ "$status" = 124 ] && echo "PASS broken QML: the greeter keeps running (locked) with the fall-back" || fail "broken QML: the greeter ended (status $status)"
            ;;
        mismatch)
            grep -q "showing Plasma's own lock screen" "$log" && echo "PASS interface mismatch: Plasma's own lock screen is shown" \
                || fail "interface mismatch: Plasma's own lock screen was not loaded"
            [ "$status" = 124 ] || fail "interface mismatch: the greeter ended (status $status)"
            ;;
        *)
            grep -q "RESULT .* 0 failed" "$log" || fail "$name: no clean result (see the log)"
            # the greeter ends with 0 only when PAM unlocked
            [ "$status" = 0 ] && echo "PASS the test password unlocks, the greeter ends (status 0)" || fail "$name: the greeter did not end unlocked (status $status)"
            ;;
    esac
    [ -n "${REBREEZE_TEST_KEEP:-}" ] && cp "$log" "$TMP/$name.log"
}
# ---- The log-out dialog ----------------------------------------------------------
# ksmserver-logout-greeter --windowed: an ordinary window, whatever the
# session. The session bus is the private one (no session manager on it), the
# system bus is out of reach, and the driver keeps the dialog's requests to
# itself: nothing can log out, suspend or shut down anything.
# name  colour scheme  size  scale  package  language  seconds
LOGOUT=${REBREEZE_LOGOUT_GREETER:-/usr/libexec/ksmserver-logout-greeter}
LOGOUT_RUNS="
logout-dark     ReBreezeEisblau        1280x720   1 logout       en 40
logout-light    ReBreezeEisblauLight   1920x1080  2 logout       de 40
logout-pristine ReBreezeEisblau        1280x720   1 pristine     en 7
logout-broken   ReBreezeEisblau        1280x720   1 brokenlogout en 7
"
run_logout() {
    local name=$1 scheme=$2 size=$3 scale=$4 pkg=$5 lang=$6 seconds=$7
    echo "== $name (log-out dialog, $scheme, $size at ${scale}00 %, package $pkg, $lang)"
    [ -x "$LOGOUT" ] || { echo "SKIP $LOGOUT is not there"; return; }
    { cat "$REPO/colors/$scheme.colors"; printf '\n[General]\nColorScheme=%s\n' "$scheme"; } >"$TMP/config/kdeglobals"
    package "$pkg"
    [ "$pkg" = logout ] && cat >"$TMP/data/plasma/shells/$ID/contents/logout/TestConfig.qml" <<EOF
import QtQuick
QtObject {
    readonly property string variant: "${name#logout-}"
    readonly property string shots: "$TMP/shots"
}
EOF
    : >"$TMP/greeter.log"; rm -f "$TMP/status"
    dbus-run-session -- bash -c '
        kwin_wayland --virtual --width "$2" --height "$3" --socket rbtest-lock --no-lockscreen >"$1/kwin.log" 2>&1 &
        K=$!
        sleep 3
        HOME="$1/home/tester" USER=tester LOGNAME=tester LANGUAGE="$6" LC_ALL="$8" QT_SCALE_FACTOR="$5" QT_FORCE_STDERR_LOGGING=1 \
            PLASMA_DEFAULT_SHELL='"$ID"' QT_LOGGING_RULES="${REBREEZE_TEST_RULES:-}qml.debug=true" \
            timeout "$7" "$4" --windowed >"$1/greeter.log" 2>&1
        echo $? >"$1/status"
        for p in $(pgrep -u "$(id -u)"); do
            [ "$p" = $$ ] || [ "$p" = "$K" ] && continue
            tr "\0" "\n" <"/proc/$p/environ" 2>/dev/null | grep -qxF "DBUS_SESSION_BUS_ADDRESS=$DBUS_SESSION_BUS_ADDRESS" && kill "$p" 2>/dev/null
        done
        sleep 1
        kill $K; sleep 1; kill -9 $K 2>/dev/null
    ' _ "$TMP" "${size%x*}" "${size#*x}" "$LOGOUT" "$scale" "$lang" "$seconds" "$([ "$lang" = de ] && echo de_DE.UTF-8 || echo en_US.UTF-8)" </dev/null >/dev/null 2>&1
    wait
    local status log="$TMP/greeter.log"
    status=$(cat "$TMP/status" 2>/dev/null || echo none)
    [ -n "$SHOTS" ] && cp "$log" "$SHOTS/$name.log"
    grep -E "(PASS|FAIL|RESULT|INFO) " "$log" | sed -E 's/^.*(PASS|FAIL|RESULT|INFO) /\1 /'
    grep -q "FAIL " "$log" && STATUS=1
    case "$pkg" in
        pristine)
            [ "$status" = 124 ] || fail "$name: the dialog ended on its own (status $status)"
            grep -q "Trying default theme" "$log" && fail "$name: the program took Plasma's dialog instead"
            grep -E "$ID/contents/[^ ]*\.qml" "$log" | sed 's/^/WARN /' | sort -u | head -20
            grep -E "$ID/contents/[^ ]*\.qml" "$log" | grep -q . && fail "$name: the dialog's own files gave warnings"
            grep -q "Trying default theme" "$log" || echo "PASS the dialog loads as it is"
            ;;
        brokenlogout)
            grep -q "Trying default theme" "$log" && echo "PASS broken QML: the program takes the dialog of Plasma's own shell" \
                || fail "$name: no fall-back reported"
            [ "$status" = 124 ] && echo "PASS broken QML: the fall-back dialog stays up" || fail "$name: the program ended (status $status)"
            ;;
        *)
            grep -E "$ID/contents/[^ ]*\.qml:[0-9]+" "$log" | grep -v -E "(PASS|FAIL|RESULT|INFO|SHOT) " | sed 's/^/WARN /' | sort -u | head -20
            grep -E "$ID/contents/[^ ]*\.qml:[0-9]+" "$log" | grep -q -v -E "(PASS|FAIL|RESULT|INFO|SHOT) " && fail "$name: warnings from the dialog's own files"
            grep -q "RESULT .* 0 failed" "$log" || fail "$name: no clean result (see the log)"
            [ "$status" = 0 ] && echo "PASS Escape cancels, the program ends (status 0)" || fail "$name: the dialog did not close (status $status)"
            ;;
    esac
    [ -n "${REBREEZE_TEST_KEEP:-}" ] && cp "$log" "$TMP/$name.log"
}
while read -r name rest; do
    [ -z "$name" ] && continue
    case " ${REBREEZE_TEST_ONLY:-$name} " in *" $name "*) ;; *) continue ;; esac
    # shellcheck disable=SC2086
    run "$name" $rest
done <<<"$RUNS"

while read -r name rest; do
    [ -z "$name" ] && continue
    case " ${REBREEZE_TEST_ONLY:-$name} " in *" $name "*) ;; *) continue ;; esac
    # shellcheck disable=SC2086
    run_logout "$name" $rest
done <<<"$LOGOUT_RUNS"

if [ -n "$SHOTS" ]; then
    cp "$TMP"/shots/*.png "$SHOTS/" 2>/dev/null && echo "screenshots: $SHOTS"
fi
# the real document portal must still be mounted (see CLAUDE.md)
if [ -d "/run/user/$(id -u)/doc" ] && ! findmnt -t fuse.portal "/run/user/$(id -u)/doc" >/dev/null 2>&1; then
    echo "WARNING: /run/user/$(id -u)/doc is no longer a fuse.portal mount – systemctl --user restart xdg-document-portal.service" >&2
fi
[ "$STATUS" = 0 ] && echo "ALL PASSED" || echo "SOME FAILED"
exit "$STATUS"
