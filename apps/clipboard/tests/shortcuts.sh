#!/bin/bash
# The shortcuts, against the real KGlobalAccel of a nested KWin in a
# throw-away session (private D-Bus session bus, home, configuration, data
# and runtime folder): the real session's shortcuts are not read or changed.
#
# Another "program" holds Meta+V first. Then: status, enable (the key moves
# to the popup's desktop file, the former owner goes into the backup),
# pressing Meta+V and Meta+. really starts the program, enable twice keeps
# one backup, disable gives the key back and removes the backup.
#
#   apps/clipboard/tests/shortcuts.sh [rebreeze-clipboard of the test build]
set -u
APP=${1:-${XDG_CACHE_HOME:-$HOME/.cache}/rebreeze/clipboard-test-build/rebreeze-clipboard}
if ! "$APP" --has-test-hooks >/dev/null 2>&1; then
    echo "$APP is no test build (or missing). Use the test build, ~/.cache/rebreeze/clipboard-test-build (tools/build.sh: rebreeze_test_build)." >&2
    exit 2
fi
HERE=$(cd "$(dirname "$0")" && pwd)
REPO=$(cd "$HERE/../../.." && pwd)
TMP=$(mktemp -d)
# SAFETY: see tests/run.sh
cleanup() {
    for p in $(pgrep -u "$(id -u)"); do
        [ "$p" != $$ ] && (tr '\0' '\n' <"/proc/$p/environ") 2>/dev/null | grep -qxF "XDG_RUNTIME_DIR=$TMP/runtime" && kill "$p" 2>/dev/null
    done
    fusermount3 -u -z "$TMP/runtime/doc" 2>/dev/null
    rm -rf --one-file-system "$TMP"
}
trap cleanup EXIT
mkdir -p "$TMP/config" "$TMP/cache" "$TMP/state" "$TMP/share/applications" "$TMP/runtime" "$TMP/home"
chmod 700 "$TMP/runtime"
: >"$TMP/runtime/doc"
# installed, not enabled: the desktop file names no shortcut yet
DESKTOP="$TMP/share/applications/org.kde.rebreeze.clipboard.desktop"
sed "s|@EXEC@|$APP|g; s|@PASTE@|X-ReBreeze-Paste=off|; /^@KEY_/d" "$REPO/apps/clipboard/org.kde.rebreeze.clipboard.desktop.in" >"$DESKTOP"
# what "./clipboard.sh enable" writes: the same with the two shortcuts
sed "s|@EXEC@|$APP|g; s|@PASTE@|X-ReBreeze-Paste=off|; s|^@KEY_HISTORY@|X-KDE-Shortcuts=Meta+V|; s|^@KEY_EMOJI@|X-KDE-Shortcuts=Meta+.|" \
    "$REPO/apps/clipboard/org.kde.rebreeze.clipboard.desktop.in" >"$TMP/enabled.desktop"

export HOME="$TMP/home"
export XDG_RUNTIME_DIR="$TMP/runtime"
unset DBUS_SESSION_BUS_ADDRESS DISPLAY
export WAYLAND_DISPLAY=rbtest-keys QT_QPA_PLATFORM=wayland
ulimit -c 0
timeout 120 dbus-run-session -- bash -c '
    export XDG_CONFIG_HOME="$1/config" XDG_CACHE_HOME="$1/cache" XDG_STATE_HOME="$1/state" XDG_DATA_HOME="$1/share"
    export XDG_CURRENT_DESKTOP=KDE QT_FORCE_STDERR_LOGGING=1 LANGUAGE=en
    APP=$2; OUT=$1/out
    kbuildsycoca6 >/dev/null 2>&1
    kwin_wayland --virtual --width 1280 --height 800 --socket rbtest-keys --no-lockscreen >"$1/kwin.log" 2>&1 &
    K=$!
    for _ in $(seq 100); do [ -S "$XDG_RUNTIME_DIR/rbtest-keys" ] && break; sleep 0.2; done
    for _ in $(seq 50); do busctl --user status org.kde.kglobalaccel >/dev/null 2>&1 && break; sleep 0.2; done
    running() { busctl --user status org.kde.rebreeze.clipboard >/dev/null 2>&1; }
    # another program holds Meta+V (as Klipper does in a real session): 0x10000056
    python3 "$3/other-shortcut.py" >"$1/other.log" 2>&1 &
    for _ in $(seq 50); do grep -q ready "$1/other.log" 2>/dev/null && break; sleep 0.1; done
    {
        echo "== status before"; "$APP" --shortcuts status
        # as clipboard.sh does: the desktop file with the shortcuts, then the keys
        echo "== enable"; cp "$1/enabled.desktop" "$XDG_DATA_HOME/applications/org.kde.rebreeze.clipboard.desktop"; kbuildsycoca6 >/dev/null 2>&1
        "$APP" --shortcuts enable; echo "exit=$?"
        echo "== status enabled"; "$APP" --shortcuts status
        echo "== backup"; cat "$XDG_DATA_HOME/rebreeze/backup/clipboard-shortcuts.json" 2>&1
        echo "== backup entries"; grep -c "\"component\"" "$XDG_DATA_HOME/rebreeze/backup/clipboard-shortcuts.json"
        echo "== enable again"; "$APP" --shortcuts enable; echo "exit=$?"
        echo "== backup entries again"; grep -c "\"component\"" "$XDG_DATA_HOME/rebreeze/backup/clipboard-shortcuts.json"
        echo "== press v"; "$APP" --test-press v
        for _ in $(seq 40); do running && break; sleep 0.25; done
        running && echo "started by Meta+V" || echo "not started"
        sleep 1
        echo "== press period"; "$APP" --test-press period
        sleep 1.5
        cat "$1"/started-*.log 2>/dev/null | sort -u; ls "$1" | tr "\n" " "; echo
        "$APP" --quit
        for _ in $(seq 20); do running || break; sleep 0.25; done
        running && echo "still running" || echo "quit"
        echo "== disable"; "$APP" --shortcuts disable; echo "exit=$?"
        echo "== status disabled"; "$APP" --shortcuts status
        echo "== backup after"; ls "$XDG_DATA_HOME/rebreeze/backup/" 2>&1
        echo "== press after disable"; "$APP" --test-press v; sleep 1.5
        running && echo "started after disable" || echo "not started after disable"
    } >"$OUT" 2>&1
    for p in $(pgrep -u "$(id -u)"); do
        [ "$p" = $$ ] || [ "$p" = "$K" ] && continue
        tr "\0" "\n" <"/proc/$p/environ" 2>/dev/null | grep -qxF "DBUS_SESSION_BUS_ADDRESS=$DBUS_SESSION_BUS_ADDRESS" && kill "$p" 2>/dev/null
    done
    sleep 1
    kill $K; sleep 1; kill -9 $K 2>/dev/null
' _ "$TMP" "$APP" "$HERE" </dev/null >/dev/null 2>&1

OUT="$TMP/out"
[ -n "${REBREEZE_TEST_LOG:-}" ] && sed "s|$TMP|<tmp>|g" "$OUT" >"$REBREEZE_TEST_LOG"
pass=0; fail=0
part() { sed -n "/^== $1\$/,/^== /p" "$OUT" | sed '1d;/^== /d'; }
check() { if eval "$2"; then pass=$((pass+1)); echo "PASS $1"; else fail=$((fail+1)); echo "FAIL $1: $(part "$3" | tr '\n' '|' | cut -c1-300)"; fi; }
check "status names the former owner of Meta+V" 'part "status before" | grep -q "^Meta+V: rbtest-other / show"' "status before"
check "enable succeeds" 'part "enable" | grep -qx "exit=0"' "enable"
check "enable says whom it took Meta+V from" 'part "enable" | grep -q "Meta+V taken from rbtest-other / show"' "enable"
check "both keys belong to the popups then" 'part "status enabled" | grep -q "^Meta+V: org.kde.rebreeze.clipboard.desktop / _launch" && part "status enabled" | grep -q "^Meta+\.: org.kde.rebreeze.clipboard.desktop / emoji"' "status enabled"
check "the former owner is in the backup" 'part "backup" | grep -q "rbtest-other"' "backup"
check "enable twice does not grow the backup" 'part "enable again" | grep -qx "exit=0" && [ "$(part "backup entries")" = "$(part "backup entries again")" ]' "backup entries again"
check "Meta+V starts the program" 'part "press v" | grep -qx "started by Meta+V"' "press v"
check "Meta+V shows the history, Meta+. the emoji picker" 'part "press period" | grep -q "SHOWN history" && part "press period" | grep -q "SHOWN emoji"' "press period"
check "--quit ends it" 'part "press period" | grep -qx "quit"' "press period"
check "disable succeeds and gives Meta+V back" 'part "disable" | grep -qx "exit=0" && part "disable" | grep -q "Meta+V given back to rbtest-other / show"' "disable"
check "afterwards every key is where it was before" '[ "$(part "status disabled")" = "$(part "status before")" ]' "status disabled"
check "the backup is gone" '! part "backup after" | grep -q clipboard-shortcuts' "backup after"
check "Meta+V no longer starts the program" 'part "press after disable" | grep -qx "not started after disable"' "press after disable"
echo "RESULT $pass passed, $fail failed"
REAL_DOC="/run/user/$(id -u)/doc"
if [ -d "$REAL_DOC" ] && ! findmnt -t fuse.portal "$REAL_DOC" >/dev/null 2>&1; then
    echo "FAIL the real document portal ($REAL_DOC) is no longer mounted: systemctl --user restart xdg-document-portal.service"
    exit 1
fi
[ "$fail" = 0 ]
