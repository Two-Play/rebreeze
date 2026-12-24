#!/bin/bash
# Tests the file picker of the desktop portal in a throw-away session: a
# nested KWin without its own window, a private D-Bus session bus, home,
# configuration and runtime folder. It calls the picker as the portal does
# (org.freedesktop.impl.portal.FileChooser), works the dialog through its
# test object and checks the answers. Nothing is installed or switched on.
#
#   apps/files/tests/picker.sh [rebreeze-files of the test build] [folder for screenshots]
set -u
APP=${1:-${XDG_CACHE_HOME:-$HOME/.cache}/rebreeze/files-test-build/rebreeze-files}
# only a test build (cmake -DREBREEZE_TEST_HOOKS=ON, tools/build.sh) obeys
# the test switches; a normal or installed program ignores them
if ! "$APP" --has-test-hooks >/dev/null 2>&1; then
    echo "$APP is no test build (or missing): its test switches are compiled out. Use the test build, ~/.cache/rebreeze/files-test-build (tools/build.sh: rebreeze_test_build)." >&2
    exit 2
fi
SHOTS=${2:-}
HERE=$(cd "$(dirname "$0")" && pwd)
# was the real document portal there before the run? (not on a CI runner)
PORTAL_BEFORE=0
findmnt "/run/user/$(id -u)/doc" 2>/dev/null | grep -q fuse.portal && PORTAL_BEFORE=1
TMP=$(mktemp -d)
# SAFETY: see run.sh – a plain file "doc" keeps a document portal started on
# the private bus from mounting a view of the real files
cleanup() {
    fusermount3 -u -z "$TMP/runtime/doc" 2>/dev/null
    rm -rf --one-file-system "$TMP"
}
trap cleanup EXIT
mkdir -p "$TMP/config" "$TMP/cache" "$TMP/state" "$TMP/runtime" "$TMP/data" "$TMP/home"
chmod 700 "$TMP/runtime"
: >"$TMP/runtime/doc"
export XDG_RUNTIME_DIR="$TMP/runtime"
unset DBUS_SESSION_BUS_ADDRESS DISPLAY
for f in kdeglobals; do
    [ -f "$HOME/.config/$f" ] && cp "$HOME/.config/$f" "$TMP/config/"
done
export XDG_DATA_DIRS="$HOME/.local/share:${XDG_DATA_DIRS:-/usr/local/share:/usr/share}"
export HOME="$TMP/home" XDG_CONFIG_HOME="$TMP/config" XDG_CACHE_HOME="$TMP/cache" \
       XDG_STATE_HOME="$TMP/state" XDG_DATA_HOME="$TMP/data" XDG_CURRENT_DESKTOP=KDE

D="$TMP/Testordner"
mkdir -p "$D/Unterordner"
echo eins >"$D/eins.txt"
echo zwei >"$D/zwei.txt"
echo bild >"$D/bild.png"
echo foto >"$D/FOTO.PNG"

# the call to the picker; not "gdbus call", which sends broken byte strings
# (current_folder, …) with GLib 2.90
cat >"$TMP/call.py" <<'EOF'
import sys
from gi.repository import Gio, GLib

method, handle, title, options = sys.argv[1:]
bus = Gio.bus_get_sync(Gio.BusType.SESSION)
values = GLib.Variant.parse(GLib.VariantType("a{sv}"), options, None, None)
args = GLib.Variant.new_tuple(GLib.Variant("o", handle), GLib.Variant("s", "org.example.App"),
                              GLib.Variant("s", ""), GLib.Variant("s", title), values)
print(bus.call_sync("org.freedesktop.impl.portal.desktop.rebreeze", "/org/freedesktop/portal/desktop",
                    "org.freedesktop.impl.portal.FileChooser", method, args, None,
                    Gio.DBusCallFlags.NONE, 40000, None).print_(True))
EOF

cat >"$TMP/test.sh" <<'EOF'
TMP=$1 APP=$2 SHOTS=$3
D="$TMP/Testordner"
passed=0 failed=0
check() { # name, haystack, needle
    case "$2" in
        *"$3"*) passed=$((passed + 1)); echo "PASS $1" ;;
        *) failed=$((failed + 1)); echo "FAIL $1: expected \"$3\" in \"$2\"" ;;
    esac
}
NAME=org.freedesktop.impl.portal.desktop.rebreeze
OBJ=/org/freedesktop/portal/desktop
ev() {
    gdbus call --session --dest $NAME --object-path /org/kde/rebreeze/files/PickerTest \
        --method org.kde.rebreeze.files.PickerTest.Eval "$1" 2>&1 | sed -E "s/^\('(.*)',\)$/\1/; s/^\(\"(.*)\",\)$/\1/"
}
count() {
    gdbus call --session --dest $NAME --object-path /org/kde/rebreeze/files/PickerTest \
        --method org.kde.rebreeze.files.PickerTest.Count 2>&1
}
shot() {
    [ -n "$SHOTS" ] && gdbus call --session --dest $NAME --object-path /org/kde/rebreeze/files/PickerTest \
        --method org.kde.rebreeze.files.PickerTest.Grab "$SHOTS/$1.png" >/dev/null
}
N=0
# ask <method> <title> <options>: opens a dialog, waits until it lists the folder
ask() {
    N=$((N + 1))
    HANDLE=$OBJ/request/test/t$N
    python3 -I "$TMP/call.py" $1 $HANDLE "$2" "$3" >"$TMP/answer" 2>&1 &
    CALL=$!
    for _ in $(seq 50); do
        sleep 0.2
        case "$(ev 'tab.folder.loading === false && tab.folder.count > 0')" in *true*) break ;; esac
    done
}
answer() { wait $CALL; cat "$TMP/answer"; }
folder="'current_folder': <b'$D'>"

kwin_wayland --virtual --width 1400 --height 900 --socket rbtest-picker --no-lockscreen >"$TMP/kwin.log" 2>&1 &
K=$!
for _ in $(seq 100); do [ -S "$XDG_RUNTIME_DIR/rbtest-picker" ] && break; sleep 0.2; done
LANGUAGE=${REBREEZE_TEST_LANGUAGE:-en} QT_FORCE_STDERR_LOGGING=1 WAYLAND_DISPLAY=rbtest-picker QT_QPA_PLATFORM=wayland \
    REBREEZE_FILES_TEST=picker "$APP" --portal >"$TMP/app.log" 2>&1 &
A=$!
gdbus wait --session --timeout 15 $NAME

# ---- open one file ----
ask OpenFile "Open a file" "{$folder}"
check "dialog opens" "$(count)" "(1,)"
check "starts in the folder asked for" "$(ev 'shownNames().join("|")')" "eins.txt"
check "nothing selected: Open is off" "$(ev 'canAccept')" "false"
ev 'selectNames(["eins.txt", "zwei.txt"])' >/dev/null
check "single selection only" "$(ev 'tab.folder.selectionCount')" ":1}"
ev 'selectNames(["eins.txt"])' >/dev/null
check "name follows the selection" "$(ev 'nameText')" "eins.txt"
shot open
ev 'accept()' >/dev/null
R=$(answer)
check "open answers success" "$R" "(uint32 0,"
check "open answers the file" "$R" "Testordner/eins.txt'"
check "dialog gone" "$(count)" "(0,)"

# ---- several files, a file type ----
ask OpenFile "Open pictures" "{$folder, 'multiple': <true>, 'filters': <[('Pictures', [(uint32 0, '*.png')]), ('Text', [(uint32 1, 'text/plain')])]>}"
NAMES=$(ev 'shownNames().join("|")')
check "filter keeps folders" "$NAMES" "Unterordner"
check "filter ignores case" "$NAMES" "FOTO.PNG"
case "$NAMES" in *eins.txt*) check "filter hides other types" "$NAMES" "no text files" ;; *) check "filter hides other types" ok ok ;; esac
ev 'chooseFilter(1)' >/dev/null
sleep 0.5
check "MIME filter" "$(ev 'shownNames().join("|")')" "zwei.txt"
ev 'selectNames(["eins.txt", "zwei.txt"])' >/dev/null
shot multiple
ev 'accept()' >/dev/null
R=$(answer)
check "both files answered" "$R" "eins.txt', 'file://"
check "chosen filter answered" "$R" "'current_filter': <('Text'"

# ---- a typed name that is not there ----
ask OpenFile "Open" "{$folder}"
ev 'typeName("fehlt.txt")' >/dev/null
ev 'accept()' >/dev/null
check "missing file keeps the dialog" "$(count)" "(1,)"
ev 'typeName("Unterordner")' >/dev/null
ev 'accept()' >/dev/null
sleep 0.5
check "typed folder is entered" "$(ev 'tab.url')" "Unterordner"
ev 'cancel()' >/dev/null
check "cancel answers 1" "$(answer)" "(uint32 1,"

# ---- choose a folder ----
ask OpenFile "" "{$folder, 'directory': <true>}"
check "only folders listed" "$(ev 'shownNames().join("|")')" '"Unterordner"'
check "default title" "$(ev 'title')" "Choose a folder"
ev 'accept()' >/dev/null
check "nothing selected: this folder" "$(answer)" "Testordner'"

# ---- save, with the app's choices ----
ask SaveFile "Save" "{$folder, 'current_name': <'neu'>, 'accept_label': <'_Export'>, 'filters': <[('Text', [(uint32 0, '*.txt')])]>, 'choices': <[('enc', 'Encoding', [('utf8', 'UTF-8'), ('latin', 'Latin-1')], 'utf8'), ('ro', 'Read only', @a(ss) [], 'false')]>}"
check "suggested name" "$(ev 'nameText')" "neu"
check "mnemonic removed from the label" "$(ev 'acceptLabel')" '"Export"'
ev 'setChoice("enc", "latin")' >/dev/null
shot save
ev 'accept()' >/dev/null
R=$(answer)
check "extension added" "$R" "Testordner/neu.txt'"
check "choice answered" "$R" "('enc', 'latin')"
check "untouched choice answered" "$R" "('ro', 'false')"

# ---- save over a file asks first ----
ask SaveFile "Save" "{'current_file': <b'$D/eins.txt'>}"
check "current_file gives folder and name" "$(ev 'tab.url + " " + nameText')" "Testordner eins.txt"
ev 'accept()' >/dev/null
sleep 0.5
check "replacing asks first" "$(count)" "(1,)"
shot replace
ev 'finish(true, ["file://'"$D"'/eins.txt"])' >/dev/null
check "replaced file answered" "$(answer)" "Testordner/eins.txt'"

# ---- a file found by the search is saved over in its own folder ----
ask SaveFile "Save" "{$folder, 'current_name': <'neu.txt'>}"
ev 'tab.navigate(Files.searchUrl("file://'"$D"'", "eins"))' >/dev/null
for _ in $(seq 25); do
    sleep 0.2
    case "$(ev 'tab.folder.isSearch && tab.folder.count > 0')" in *true*) break ;; esac
done
ev 'selectNames(["eins.txt"])' >/dev/null
check "search result: name follows" "$(ev 'nameText')" "eins.txt"
ev 'accept()' >/dev/null
sleep 0.5
# the folder of the file (where it exists: asks to replace), not the home folder
check "search result: saved in the file's folder" "$(count)" "(1,)"
ev 'finish(false, [])' >/dev/null
answer >/dev/null

# ---- several files into a folder ----
ask SaveFiles "Save all" "{$folder, 'files': <[b'a.dat', b'b.dat']>}"
ev 'accept()' >/dev/null
R=$(answer)
check "every name in the folder" "$R" "Testordner/a.dat', 'file://"
check "second name too" "$R" "Testordner/b.dat'"

# ---- names with folders or dots in them are cut to the name ----
ask SaveFiles "Save all" "{$folder, 'files': <[b'../evil.dat', b'/abs/c.dat', b'..']>}"
ev 'accept()' >/dev/null
R=$(answer)
check "folder part of a name is dropped" "$R" "Testordner/evil.dat'"
check "absolute name is cut to its name" "$R" "Testordner/c.dat'"
case "$R" in *..*) check "no .. in the answer" "$R" "no dots" ;; *) check "no .. in the answer" ok ok ;; esac

# ---- the app gives up ----
ask OpenFile "Open" "{$folder}"
gdbus call --session --dest $NAME --object-path $HANDLE --method org.freedesktop.impl.portal.Request.Close >/dev/null 2>&1
check "closed request answers 2" "$(answer)" "(uint32 2,"
check "closed request: dialog gone" "$(count)" "(0,)"

echo "RESULT $passed passed, $failed failed"
kill $A
# the services first, then KWin: else they abort, and every crash is
# reported to the real session
for p in $(pgrep -u "$(id -u)"); do
    [ "$p" = $$ ] || [ "$p" = "$K" ] && continue
    tr "\0" "\n" <"/proc/$p/environ" 2>/dev/null | grep -qxF "DBUS_SESSION_BUS_ADDRESS=$DBUS_SESSION_BUS_ADDRESS" && kill "$p" 2>/dev/null
done
sleep 1
kill $K
sleep 1
kill -9 $A $K 2>/dev/null
echo $((failed > 0)) >"$TMP/status"
EOF

[ -n "$SHOTS" ] && mkdir -p "$SHOTS"
# set before the private bus starts: services it starts on demand must find
# the nested KWin. With the real session's WAYLAND_DISPLAY and a private
# runtime folder they abort, and every crash is reported to the real session
export WAYLAND_DISPLAY=rbtest-picker QT_QPA_PLATFORM=wayland
ulimit -c 0
timeout "${REBREEZE_TEST_TIMEOUT:-180}" dbus-run-session -- bash "$TMP/test.sh" "$TMP" "$APP" "$SHOTS" </dev/null 2>/dev/null
# services the private bus started (secret store, portals, …) stay behind:
# end those with this test's runtime folder, nothing else
for p in $(pgrep -u "$(id -u)"); do
    (tr '\0' '\n' <"/proc/$p/environ") 2>/dev/null | grep -qxF "XDG_RUNTIME_DIR=$TMP/runtime" && [ "$p" != $$ ] && kill "$p" 2>/dev/null
done
grep -E "qrc:|TypeError|ReferenceError" "$TMP/app.log" | grep -v /usr/ | sort -u | head -20
[ -n "${REBREEZE_TEST_LOG:-}" ] && cp "$TMP/app.log" "$REBREEZE_TEST_LOG"
# the real document portal must still be mounted (see CLAUDE.md)
if [ "$PORTAL_BEFORE" = 1 ] && ! findmnt "/run/user/$(id -u)/doc" 2>/dev/null | grep -q fuse.portal; then
    echo "FAIL the real document portal is not mounted any more"
    echo 1 >"$TMP/status"
fi
exit "$(cat "$TMP/status" 2>/dev/null || echo 1)"
