#!/bin/bash
# Tests ReBreeze's window management (docs/windows.md) in throw-away
# sessions: a nested KWin without a window of its own (virtual screens), a
# private D-Bus session bus, private configuration, data, cache and runtime
# folders. ./windows.sh itself installs and enables the parts in there;
# nothing is installed in, and nothing is sent to, the real desktop.
#
#   kwin/tests/windows/run.sh [scenario …]      (or: ./windows.sh test)
#   REBREEZE_TEST_OUT=folder …   keep the screenshots (test windows only) and logs
#
# Needs kwin_wayland, python3 (python3-dbus for the screenshots),
# kpackagetool6, kreadconfig6/kwriteconfig6; nothing is built.
# Pointer and keyboard are made up through KWin's org_kde_kwin_fake_input
# (client.py), the windows are plain coloured Wayland windows (client.py).
#
# Scenarios (each in a session of its own):
#   main    one screen 1280x800 with a panel at the bottom, dark scheme:
#           every area of every layout by keyboard, the flyout with the
#           mouse, snap assist, the bar at the top edge, the old size when a
#           window is dragged away (also after it was maximised), neighbours
#           following a resize, the window switcher (shows, walks, activates
#           by keyboard and mouse, many windows), the overview and the
#           desktop shortcuts, disabling gives every setting back
#   wide    two screens 1920x1080: thirds, areas on the second screen, a
#           window brought over from the other screen by the assist
#   scaled  one screen at 200 % (1280x800 logical, 2560x1600 pixels), light scheme: areas,
#           the switcher within the screen
#
# Everything is inside one block that bash reads completely before it runs
# it (see apps/settings/tests/run.sh).
{
export LC_ALL=C.UTF-8
HERE=$(cd "$(dirname "$0")" && pwd)
REPO=$(cd "$HERE/../../.." && pwd)
CLIENT="$HERE/client.py"

if [ "${1:-}" != --inside ]; then
    for c in kwin_wayland python3 kpackagetool6 kreadconfig6 kwriteconfig6 dbus-run-session; do
        command -v $c >/dev/null || { echo "$c is not installed: nothing can be tested here" >&2; exit 2; }
    done
    SCENARIOS=${*:-main wide scaled}
    TMP=$(mktemp -d)
    # SAFETY (CLAUDE.md): a private D-Bus session can start its own
    # xdg-document-portal, which mounts a live view of the user's real
    # files at $XDG_RUNTIME_DIR/doc. A plain file "doc" keeps it from
    # mounting there, and the clean-up never crosses into a mount.
    for s in $SCENARIOS; do
        mkdir -p "$TMP/$s/runtime" "$TMP/$s/config" "$TMP/$s/data" "$TMP/$s/cache" "$TMP/$s/state" "$TMP/$s/home" "$TMP/$s/shots"
        chmod 700 "$TMP/$s/runtime"
        : >"$TMP/$s/runtime/doc"
    done
    cleanup() {
        # only processes of this test: those with one of its runtime folders
        for p in $(pgrep -u "$(id -u)"); do
            [ "$p" != $$ ] && (tr '\0' '\n' <"/proc/$p/environ") 2>/dev/null | grep -q "^XDG_RUNTIME_DIR=$TMP/[a-z]*/runtime\$" && kill "$p" 2>/dev/null
        done
        for s in $SCENARIOS; do fusermount3 -u -z "$TMP/$s/runtime/doc" 2>/dev/null; done
        rm -rf --one-file-system "$TMP"
    }
    trap cleanup EXIT
    REAL_RUNTIME=${XDG_RUNTIME_DIR:-/run/user/$(id -u)}
    unset DBUS_SESSION_BUS_ADDRESS WAYLAND_DISPLAY DISPLAY XDG_CURRENT_DESKTOP KDE_FULL_SESSION LANGUAGE
    rc=0
    for s in $SCENARIOS; do
        case $s in main|wide|scaled) ;; *) echo "unknown scenario: $s" >&2; exit 2 ;; esac
        echo "== $s"
        XDG_RUNTIME_DIR="$TMP/$s/runtime" XDG_CONFIG_HOME="$TMP/$s/config" XDG_DATA_HOME="$TMP/$s/data" \
        XDG_CACHE_HOME="$TMP/$s/cache" XDG_STATE_HOME="$TMP/$s/state" HOME="$TMP/$s/home" WIN_TMP="$TMP/$s" \
            dbus-run-session -- bash "$0" --inside "$s" 2>"$TMP/$s/session.log" | tee "$TMP/$s/result.log"
        tail -1 "$TMP/$s/result.log" | grep -q ' passed, 0 failed$' || rc=1
        if [ -n "${REBREEZE_TEST_OUT:-}" ]; then
            mkdir -p "$REBREEZE_TEST_OUT" && cp "$TMP/$s"/shots/*.png "$REBREEZE_TEST_OUT"/ 2>/dev/null
            for f in kwin enable disable uninstall session input windows; do cp "$TMP/$s/$f.log" "$REBREEZE_TEST_OUT/$f-$s.log" 2>/dev/null; done
        fi
    done
    echo "== total: $(cat "$TMP"/*/result.log | grep -c '^ok ') passed, $(cat "$TMP"/*/result.log | grep -c '^FAIL ') failed"
    # the real document portal must still be there (CLAUDE.md)
    if [ -d "$REAL_RUNTIME" ] && ! findmnt -t fuse.portal "$REAL_RUNTIME/doc" >/dev/null 2>&1; then
        echo "WARNING: the document portal of the real session is not mounted at $REAL_RUNTIME/doc." >&2
        echo "         Repair: systemctl --user restart xdg-document-portal.service" >&2
    fi
    exit $rc
fi

# ---- inside the private session -----------------------------------------------
SCENARIO=$2
TMP=$WIN_TMP
SHOTS="$TMP/shots"
pass=0; fail=0
ok()   { pass=$((pass+1)); echo "ok   $1"; }
bad()  { fail=$((fail+1)); echo "FAIL $1"; }
note() { echo "     $1"; }
check() { if eval "$2"; then ok "$1"; else bad "$1"; fi; }

case $SCENARIO in
    main)   KWIN_ARGS="--width 1280 --height 800"; SCHEME=ReBreezeEisblau; SW=1280; SH=800; PANEL=48 ;;
    wide)   KWIN_ARGS="--width 1920 --height 1080 --output-count 2"; SCHEME=ReBreezeEisblau; SW=1920; SH=1080; PANEL=0 ;;
    scaled) KWIN_ARGS="--width 640 --height 400 --scale 2"; SCHEME=ReBreezeEisblauLight; SW=1280; SH=800; PANEL=0 ;;
esac
ACCENT=$(sed -n '/^\[Colors:Selection\]/,/^\[/s/^BackgroundNormal=//p' "$REPO/colors/$SCHEME.colors" | head -1 \
         | awk -F, '{printf "#%02x%02x%02x", $1, $2, $3}')

# the look of the desktop: colour scheme, Plasma style, and Klassy's decoration when it is there
cp "$REPO/colors/$SCHEME.colors" "$XDG_CONFIG_HOME/kdeglobals"
mkdir -p "$XDG_DATA_HOME/plasma/desktoptheme" "$XDG_CONFIG_HOME/klassy"
cp -r "$REPO/desktoptheme/rebreeze" "$XDG_DATA_HOME/plasma/desktoptheme/rebreeze"
printf '[Theme]\nname=rebreeze\n' >"$XDG_CONFIG_HOME/plasmarc"
printf '[Layout]\nUse=true\nLayoutList=us\n' >"$XDG_CONFIG_HOME/kxkbrc"     # the key codes below are those of a US keyboard
cat >"$XDG_CONFIG_HOME/kwinrc" <<CONF
[Windows]
Placement=Centered
[TabBox]
LayoutName=compact
[Effect-overview]
BorderActivate=7
[org.kde.kdecoration2]
ButtonsOnLeft=M
ButtonsOnRight=IAX
BorderSize=None
BorderSizeAuto=false
CONF
if [ -n "$(find /usr/lib64/qt6/plugins /usr/lib/qt6/plugins -name 'org.kde.klassy.so' 2>/dev/null | head -1)" ]; then
    printf 'library=org.kde.klassy\ntheme=Klassy\n' >>"$XDG_CONFIG_HOME/kwinrc"
    cp "$REPO/klassy/rebreeze.klassyrc" "$XDG_CONFIG_HOME/klassy/klassyrc"
fi

export KWIN_SCREENSHOT_NO_PERMISSION_CHECKS=1 KWIN_WAYLAND_NO_PERMISSION_CHECKS=1 QT_QPA_PLATFORMTHEME= QT_LOGGING_TO_CONSOLE=1
# shellcheck disable=SC2086
kwin_wayland --virtual $KWIN_ARGS --no-lockscreen --socket wayland-rbwin >"$TMP/kwin.log" 2>&1 &
KWIN=$!
kwin() { dbus-send --session --print-reply --dest=org.kde.KWin "$@" 2>&1; }
for i in $(seq 1 100); do
    [ -S "$XDG_RUNTIME_DIR/wayland-rbwin" ] && kwin /KWin org.kde.KWin.currentDesktop >/dev/null 2>&1 && break
    sleep 0.1
done
if ! kill -0 $KWIN 2>/dev/null || [ ! -S "$XDG_RUNTIME_DIR/wayland-rbwin" ]; then
    echo "The nested KWin did not start:"; tail -20 "$TMP/kwin.log"
    echo "0 passed, 1 failed"; exit 2
fi
export WAYLAND_DISPLAY=wayland-rbwin
unset QT_LOGGING_TO_CONSOLE

# ---- tools -----------------------------------------------------------------------
mkfifo "$TMP/in" "$TMP/out"
python3 -I "$CLIENT" input <"$TMP/in" >"$TMP/out" 2>"$TMP/input.log" &
exec 3>"$TMP/in" 4<"$TMP/out"
if ! read -r -t 10 ready <&4 || [ "$ready" != ready ]; then
    echo "No made-up input: $(cat "$TMP/input.log")"
    kill $KWIN; echo "0 passed, 1 failed"; exit 2
fi
inp()   { echo "$*" >&3; read -r -t 10 _ <&4; }
key()   { for k in "$@"; do inp key "$k" 1; inp key "$k" 0; done; }
# evdev key codes
ESC=1; K1=2; K2=3; K3=4; K4=5; K5=6; K6=7; TAB=15; ENTER=28; CTRL=29; KD=32; SHIFT=42; KZ=44; ALT=56; F4=62
UP=103; LEFT=105; RIGHT=106; DOWN=108; META=125
chord() {  # chord <modifier …> -- <key>
    local mods=() k
    while [ "$1" != -- ]; do mods+=("$1"); shift; done
    shift
    for k in "${mods[@]}"; do inp key "$k" 1; done
    inp wait 40; key "$1"
    for k in "${mods[@]}"; do inp key "$k" 0; done
}
shortcut() { dbus-send --session --print-reply --dest=org.kde.kglobalaccel /component/kwin \
                 org.kde.kglobalaccel.Component.invokeShortcut "string:$1" >/dev/null 2>&1; }
shot()  { python3 -I "$CLIENT" shot "$SHOTS/$1.png" 2>>"$TMP/shot.log"; }
win()   { python3 -I "$CLIENT" window "$@" >/dev/null 2>>"$TMP/windows.log" & sleep 0.45; }
active_effects() { kwin /Effects org.freedesktop.DBus.Properties.Get string:org.kde.kwin.Effects string:activeEffects; }
effect_active()  { active_effects | grep -q "\"$1\""; }
loaded() { kwin /Effects org.kde.kwin.Effects.isEffectLoaded "string:$1" | grep -q 'boolean true'; }
kread() { kreadconfig6 --file kwinrc --group "$1" --key "$2" --default "${3:-}"; }

DUMPS=0
dump() {  # every window of the nested KWin, one line each, to $TMP/dump.txt
    DUMPS=$((DUMPS+1))
    local tag="d$DUMPS" id
    sed "s/DUMPTAG/$tag/" "$HERE/dump.js" >"$TMP/dump.js"
    id=$(kwin /Scripting org.kde.kwin.Scripting.loadScript "string:$TMP/dump.js" "string:rbdump$DUMPS" | awk '/int32/{print $2}')
    kwin "/Scripting/Script$id" org.kde.kwin.Script.run >/dev/null
    for i in 1 2 3 4 5 6 7 8 9 10; do
        grep -q "RBDUMP $tag end" "$TMP/kwin.log" && break
        sleep 0.05
    done
    kwin /Scripting org.kde.kwin.Scripting.unloadScript "string:rbdump$DUMPS" >/dev/null
    grep "RBDUMP $tag " "$TMP/kwin.log" | sed "s/.*RBDUMP $tag //" >"$TMP/dump.txt"
}
geo()    { sed -n "s/^caption=\"$1\" x=\([-0-9]*\) y=\([-0-9]*\) w=\([0-9]*\) h=\([0-9]*\) .*/\1 \2 \3 \4/p" "$TMP/dump.txt" | head -1; }
field()  { sed -n "s/^caption=\"$1\" .* $2=\([^ ]*\).*/\1/p" "$TMP/dump.txt" | head -1; }
g4()     { read -r g1 g2 g3 g4 <<<"$(geo "$1")"; }   # the geometry of a window as g1 (x) g2 (y) g3 (w) g4 (h)
active() { sed -n 's/^caption="\([^"]*\)" .* active=1 .*/\1/p' "$TMP/dump.txt" | head -1; }
# wait_geo <caption> "<x> <y> <w> <h>": until the window is there (the client has to follow), at most 3 s
wait_geo() {
    local i
    for i in $(seq 1 20); do
        dump
        [ "$(geo "$1")" = "$2" ] && return 0
        sleep 0.15
    done
    return 1
}
expect_geo() {  # expect_geo <what> <caption> "<x> <y> <w> <h>"
    if wait_geo "$2" "$3"; then ok "$1"; else bad "$1: $2 is at $(geo "$2"), expected $3"; fi
}
# the pixels of an area: zone <area x y w h> <fractions x y w h>, the edges rounded as layouts.js does
zone() {
    awk -v ax="$1" -v ay="$2" -v aw="$3" -v ah="$4" -v fx="$5" -v fy="$6" -v fw="$7" -v fh="$8" 'BEGIN {
        l = int(ax + fx * aw + 0.5); t = int(ay + fy * ah + 0.5)
        r = int(ax + (fx + fw) * aw + 0.5); b = int(ay + (fy + fh) * ah + 0.5)
        print l, t, r - l, b - t }'
}
T=0.3333333333; TT=0.6666666667
# the layouts as docs/windows.md lists them (written down here a second time on purpose)
layout_zones() {  # layout_zones <id>: one "fx fy fw fh" per line
    case $1 in
        halves)      printf '%s\n' "0 0 0.5 1" "0.5 0 0.5 1" ;;
        wide-left)   printf '%s\n' "0 0 $TT 1" "$TT 0 $T 1" ;;
        thirds)      printf '%s\n' "0 0 $T 1" "$T 0 $T 1" "$TT 0 $T 1" ;;
        half-stack)  printf '%s\n' "0 0 0.5 1" "0.5 0 0.5 0.5" "0.5 0.5 0.5 0.5" ;;
        quarters)    printf '%s\n' "0 0 0.5 0.5" "0.5 0 0.5 0.5" "0 0.5 0.5 0.5" "0.5 0.5 0.5 0.5" ;;
        wide-middle) printf '%s\n' "0 0 0.25 1" "0.25 0 0.5 1" "0.75 0 0.25 1" ;;
    esac
}
open_flyout() {  # the shortcut as KWin registered it; the keys themselves are tried once in "main"
    shortcut "ReBreeze Snap Layouts"
    for i in 1 2 3 4 5 6 7 8 9 10; do effect_active rebreeze-snap && return 0; sleep 0.1; done
    return 1
}
closed() {  # the scene of the effect is gone
    for i in 1 2 3 4 5 6 7 8 9 10; do effect_active rebreeze-snap || return 0; sleep 0.1; done
    return 1
}
# drag <caption> <x> <y> …: press on the title bar of a window and move the pointer through the places; the button stays down
drag() {
    local g x y
    dump; g=$(geo "$1"); set -- $g "${@:2}"
    x=$(( $1 + $3 / 4 )); y=$(( $2 + 14 ))      # left of the middle: in a narrow window the buttons reach that far
    inp move $x $y; inp wait 60; inp button 272 1; inp wait 120; inp move $((x + 6)) $((y + 6)); inp wait 450
    shift 4
    while [ $# -ge 2 ]; do inp move "$1" "$2"; inp wait 120; shift 2; done
}
drop() { inp button 272 0; inp wait 150; }

AX=0; AY=0; AW=$SW; AH=$((SH - PANEL))
[ "$PANEL" -gt 0 ] && { python3 -I "$CLIENT" panel "#303844" "$PANEL" >/dev/null 2>>"$TMP/windows.log" & sleep 0.5; }

# ---- 0. windows.sh switches everything on --------------------------------------------
check "nothing of ReBreeze is loaded before" '! loaded rebreeze-snap'
( cd "$REPO" && bash ./windows.sh enable ) >"$TMP/enable.log" 2>&1
check "windows.sh enable runs" '[ $? = 0 ]'
sleep 0.5
check "the snap effect is loaded from the installed package" 'loaded rebreeze-snap'
check "the switcher layout is set, the old one is remembered" \
    '[ "$(kread TabBox LayoutName)" = rebreeze ] && grep -q "^LayoutName=compact" "$XDG_DATA_HOME/rebreeze-windows/previous"'
check "the desktop shortcuts are registered" \
    'dbus-send --session --print-reply --dest=org.kde.kglobalaccel /component/kwin org.kde.kglobalaccel.Component.shortcutNames | grep -q "ReBreeze Add Desktop"'
check "Meta+Tab now opens the overview" \
    'dbus-send --session --print-reply --dest=org.kde.kglobalaccel /kglobalaccel org.kde.KGlobalAccel.shortcut "array:string:kwin,Overview,KWin,Toggle Overview" | grep -q "int32 285212673"'
grep -q "could not be reached" "$TMP/enable.log" && note "$(grep 'could not' "$TMP/enable.log")"

if [ "$SCENARIO" = main ]; then
# ======================================================================================
win Blue "#2060c0" 700 500 org.kde.dolphin
win Orange "#d07020" 500 400 org.kde.konsole
win Green "#208040" 600 300 org.kde.kate
dump
check "three test windows are open, the last one is active" '[ "$(active)" = Green ] && [ -n "$(geo Blue)" ] && [ -n "$(geo Orange)" ]'
GREEN0=$(geo Green); g4 Orange; ORANGE0="$g3 $g4"

# ---- 1. the flyout, by keyboard: every area of every layout -------------------------
chord $META -- $KZ
if closed && ! effect_active rebreeze-snap; then sleep 0.3; fi
if effect_active rebreeze-snap; then
    ok "Meta+Z opens the flyout"
else
    note "the keys Meta+Z did not open the flyout in the nested session; using the registered shortcut"
    check "the shortcut opens the flyout" 'open_flyout'
fi
shot flyout-dark
key $ESC
check "Escape closes the flyout, the window stays where it was" 'closed && dump && [ "$(geo Green)" = "$GREEN0" ]'

L=0
for layout in halves wide-left half-stack quarters; do
    L=$((L+1)); Z=0
    while read -r fx fy fw fh; do
        Z=$((Z+1))
        open_flyout
        eval "key \$K$L \$K$Z"
        sleep 0.25
        # the assist offers the other windows: not wanted here
        effect_active rebreeze-snap && key $ESC
        closed
        expect_geo "$layout, area $Z: the window fills it (above the panel)" Green "$(zone $AX $AY $AW $AH $fx $fy $fw $fh)"
    done < <(layout_zones $layout)
done
open_flyout; key $K5; sleep 0.2
check "a layout this screen does not offer cannot be chosen (the fifth of four)" 'effect_active rebreeze-snap'
key $ESC; closed

# arrow keys and Return: from the first area one to the right
open_flyout; key $RIGHT $ENTER; sleep 0.3
effect_active rebreeze-snap && key $ESC; closed
expect_geo "arrow right and Return: the right half" Green "$(zone $AX $AY $AW $AH 0.5 0 0.5 1)"

# ---- 2. the flyout with the mouse -----------------------------------------------------
open_flyout; sleep 0.3
shot flyout-mouse
# the first area is the chosen one: its box in the picture gives the place of all others
# (pictures 104 wide and 12 apart, two columns, see Scene.qml)
if box=$(python3 -I "$CLIENT" find "$SHOTS/flyout-mouse.png" "$ACCENT" 10); then
    set -- $box
    # quarters is the fourth picture (second row, second column); its lower right area
    mx=$(awk -v x="$1" 'BEGIN{print int(x + 104 + 12 + 104 * 0.75)}')
    my=$(awk -v y="$2" -v h="$4" 'BEGIN{print int(y + h + 12 + h * 0.75)}')
    inp move $mx $my; inp wait 200
    shot flyout-hover
    inp button 272 1; inp button 272 0; sleep 0.3
    effect_active rebreeze-snap && key $ESC; closed
    expect_geo "a click on an area in the flyout: the lower right quarter" Green "$(zone $AX $AY $AW $AH 0.5 0.5 0.5 0.5)"
else
    bad "the chosen area was not found in the picture of the flyout (accent $ACCENT)"
fi
open_flyout; inp move 30 30; inp button 272 1; inp button 272 0
check "a click beside the flyout closes it" 'closed'

# ---- 3. snap assist ------------------------------------------------------------------
open_flyout; key $K1 $K1; sleep 0.6
check "after choosing an area the assist offers the other windows" 'effect_active rebreeze-snap'
shot assist-dark
expect_geo "the chosen window is in the left half meanwhile" Green "$(zone $AX $AY $AW $AH 0 0 0.5 1)"
key $ENTER; sleep 0.3
check "with both areas filled the assist is done" 'closed'
expect_geo "Return in the assist: the window used last before fills the right half" Orange "$(zone $AX $AY $AW $AH 0.5 0 0.5 1)"
dump; check "the window chosen in the assist is active" '[ "$(active)" = Orange ]'

# three areas: the assist goes on to the next one, the second window by arrow key
kwin /KWin org.kde.KWin.reconfigure >/dev/null
open_flyout; key $K3 $K1; sleep 0.6
key $ENTER; sleep 0.5
check "half-stack: after the second area the third is offered" 'effect_active rebreeze-snap'
shot assist-next
key $ENTER; sleep 0.3
closed
dump
A=$(zone $AX $AY $AW $AH 0.5 0 0.5 0.5); B=$(zone $AX $AY $AW $AH 0.5 0.5 0.5 0.5)
check "half-stack: three windows fill the three areas" \
    '{ [ "$(geo Blue)" = "$A" ] && [ "$(geo Green)" = "$B" ]; } || { [ "$(geo Green)" = "$A" ] && [ "$(geo Blue)" = "$B" ]; }'
note "Blue $(geo Blue), Orange $(geo Orange), Green $(geo Green)"

# ---- 4. dragged away: the old size ---------------------------------------------------
drag Orange 500 300 520 320
dump; g4 Orange
check "a placed window that is dragged away gets the size back it was opened with (is ${g3}x$g4)" '[ "$g3 $g4" = "$ORANGE0" ]'
check "it stays under the pointer" '[ "$g1" -le 520 ] && [ $(( g1 + g3 )) -ge 520 ] && [ "$g2" -le 320 ] && [ $(( g2 + 40 )) -ge 320 ]'
drop
dump; g4 Orange
check "after the drop it keeps that size" '[ "$g3 $g4" = "$ORANGE0" ]'

# maximised, then placed, then dragged away: the size from before it was maximised
kwin /KWin org.kde.KWin.reconfigure >/dev/null
shortcut "Window Maximize"; sleep 0.5
dump; check "the window is maximised" '[ "$(field Orange max)" = 3 ]'
open_flyout; key $K1 $K2; sleep 0.4; effect_active rebreeze-snap && key $ESC; closed
expect_geo "a maximised window can be placed" Orange "$(zone $AX $AY $AW $AH 0.5 0 0.5 1)"
drag Orange 600 300; drop
dump; g4 Orange
check "dragged away it has the size from before it was maximised (is ${g3}x$g4)" '[ "$g3 $g4" = "$ORANGE0" ]'

# ---- 5. the bar at the top edge ---------------------------------------------------------
drag Orange 640 120 640 40 640 30
dump
BAR=$(geo rebreeze-snap-bar)
check "dragging a window to the top edge shows the bar with the layouts" '[ -n "$BAR" ]'
if [ -n "$BAR" ]; then
    set -- $BAR; g4 rebreeze-snap-bar
    check "the bar is at the top, in the middle of the screen" '[ "$g2" -le 16 ] && [ $(( g1 + g3 / 2 )) -ge 630 ] && [ $(( g1 + g3 / 2 )) -le 650 ]'
    # four pictures 88 wide and 10 apart (LayoutGrid.qml); the picture of a layout has the shape of the usable area
    th=$(awk -v w=$AW -v h=$AH 'BEGIN{print int(88 * h / w + 0.5)}')
    left=$(( $1 + ($3 - (4 * 88 + 3 * 10)) / 2 )); top=$(( $2 + ($4 - th) / 2 ))
    # the second picture (wide-left), its right area
    bx=$(awk -v l=$left 'BEGIN{print int(l + 98 + 88 * 5 / 6)}'); by=$(( top + th / 2 ))
    inp move $bx $by; inp wait 300
    shot bar-dark
    dump; check "the area under the pointer is shown on the screen" '[ -n "$(geo rebreeze-snap-target)" ]'
    drop; sleep 0.5
    effect_active rebreeze-snap && ok "after the drop the assist offers the other windows" || note "no assist after the drop"
    effect_active rebreeze-snap && key $ESC; closed
    expect_geo "dropped on an area of the bar: the right third" Orange "$(zone $AX $AY $AW $AH $TT 0 $T 1)"
    dump; check "the bar is gone after the drop" '[ -z "$(geo rebreeze-snap-bar)" ]'
else
    drop
fi
# a drop at the top edge beside the bar is still KWin's own "maximise"
drag Orange 200 300; drop
drag Orange 120 40 120 0; inp wait 400; drop; sleep 0.6
dump; check "the top edge beside the bar still maximises (KWin's own)" '[ "$(field Orange max)" = 3 ]'
shortcut "Window Maximize"; sleep 0.4

# ---- 6. resizing a placed window: the neighbour follows -------------------------------
shortcut "Window Maximize"; sleep 0.1; dump; [ "$(field Orange max)" = 3 ] && { shortcut "Window Maximize"; sleep 0.3; }
kwin /KWin org.kde.KWin.reconfigure >/dev/null
# Orange is active: left half, then Blue in the right half through the assist
open_flyout; key $K1 $K1; sleep 0.6
dump; FIRST=$(active)
key $ENTER; sleep 0.4; effect_active rebreeze-snap && key $ESC; closed
dump; SECOND=$(active)
expect_geo "two windows side by side" "$FIRST" "$(zone $AX $AY $AW $AH 0 0 0.5 1)"
# Meta + right button resizes; near the right edge of the left window: that edge
inp key $META 1; inp move 600 300; inp wait 60; inp button 273 1; inp wait 100; inp move 650 300; inp wait 100; inp move 700 300; inp wait 150
inp button 273 0; inp key $META 0; sleep 0.5
dump; g4 "$FIRST"
note "$FIRST after the resize: $(geo "$FIRST"); $SECOND: $(geo "$SECOND")"
check "the left window is wider after the resize" '[ "$g3" -gt 660 ]'
NEW=$(( g1 + g3 ))
expect_geo "the right window starts where the left one ends and keeps its right edge" "$SECOND" "$NEW 0 $(( AW - NEW )) $AH"

# ---- 7. the window switcher ---------------------------------------------------------------
for w in Blue Orange Green; do drag $w 400 400; drop; done      # all floating again
dump; START=$(active)
inp key $ALT 1; inp wait 40; key $TAB; sleep 0.6
dump; SWITCHER=$(geo rebreeze-switcher)
check "Alt+Tab shows the ReBreeze switcher" '[ -n "$SWITCHER" ]'
shot switcher-dark
if [ -n "$SWITCHER" ]; then
    set -- $SWITCHER; g4 rebreeze-switcher
    check "the switcher is in the middle of the screen" \
        '[ $(( g1 + g3 / 2 )) -ge 630 ] && [ $(( g1 + g3 / 2 )) -le 650 ] && [ $(( g2 + g4 / 2 )) -ge 390 ] && [ $(( g2 + g4 / 2 )) -le 410 ]'
    for i in 1 2 3 4 5; do      # it fades in
        n=$(python3 -I "$CLIENT" count "$SHOTS/switcher-dark.png" "$1" "$2" "$3" "$4" "$ACCENT" 10)
        [ "${n:-0}" -ge 300 ] && break
        sleep 0.3; shot switcher-dark
    done
    check "the chosen window is framed in the accent colour ($n pixels of $ACCENT)" '[ "${n:-0}" -ge 300 ]'
    H3=$4
fi
key $TAB; sleep 0.2; key $LEFT; sleep 0.2; key $RIGHT; sleep 0.2
inp key $ALT 0; sleep 0.5
dump; THIRD=$(active)
check "Tab twice (and the arrow keys back and forth), release: the third window is active" \
    '[ -n "$THIRD" ] && [ "$THIRD" != "$START" ] && [ -z "$(geo rebreeze-switcher)" ]'
# back with Alt+Shift+Tab
inp key $ALT 1; inp key $SHIFT 1; inp wait 40; key $TAB; sleep 0.4; inp key $SHIFT 0; inp key $ALT 0; sleep 0.5
dump; check "Alt+Shift+Tab walks the other way" '[ "$(active)" != "$THIRD" ]'
# Escape leaves everything as it is
dump; BEFORE=$(active)
inp key $ALT 1; inp wait 40; key $TAB; sleep 0.4; key $ESC; sleep 0.2; inp key $ALT 0; sleep 0.4
dump; check "Escape closes the switcher without switching" '[ "$(active)" = "$BEFORE" ] && [ -z "$(geo rebreeze-switcher)" ]'
# the mouse: a click on the third picture
inp key $ALT 1; inp wait 40; key $TAB; sleep 0.6
dump; set -- $(geo rebreeze-switcher)
if [ $# = 4 ]; then
    inp move $(( $1 + $3 * 5 / 6 )) $(( $2 + $4 / 2 )); inp wait 150
    shot switcher-hover
    inp button 272 1; inp button 272 0; sleep 0.4
    inp key $ALT 0; sleep 0.4
    dump; check "a click on a picture activates that window and closes the switcher" '[ "$(active)" != "$BEFORE" ] && [ -z "$(geo rebreeze-switcher)" ]'
else
    inp key $ALT 0; bad "the switcher did not show for the mouse test"
fi
# many windows: rows, within the screen, once round
for i in 1 2 3 4 5 6 7 8 9 10 11; do win "W$i" "#$((i % 9 + 1))0$((9 - i % 9))080" 420 300; done
dump; BEFORE=$(active)
inp key $ALT 1; inp wait 40; key $TAB; sleep 0.8
dump; g4 rebreeze-switcher
shot switcher-many
check "14 windows: the switcher uses several rows and stays inside the screen (is ${g3:-?}x${g4:-?})" \
    '[ -n "$g4" ] && [ "$g4" -gt "${H3:-0}" ] && [ "$g3" -le $(( SW * 9 / 10 + 40 )) ] && [ "$g4" -le $(( SH * 8 / 10 + 40 )) ] && [ "$g1" -ge 0 ] && [ "$g2" -ge 0 ]'
for i in 1 2 3 4 5 6 7 8 9 10 11 12 13; do key $TAB; done
sleep 0.3; inp key $ALT 0; sleep 0.5
dump; check "14 times Tab leads back to the window it started from" '[ "$(active)" = "$BEFORE" ]'

# ---- 8. overview and desktops --------------------------------------------------------------
chord $META -- $TAB; sleep 1.2
check "Meta+Tab opens KWin's overview" 'effect_active overview'
shot overview-dark
key $ESC; sleep 0.8
check "Escape closes the overview" '! effect_active overview'
count() { kwin /VirtualDesktopManager org.freedesktop.DBus.Properties.Get string:org.kde.KWin.VirtualDesktopManager string:count | awk '/uint32/{print $3}'; }
current() { kwin /KWin org.kde.KWin.currentDesktop | awk '/int32/{print $2}'; }
chord $META $CTRL -- $KD; sleep 0.5
note "desktops: $(count), current: $(current)"
check "Meta+Ctrl+D makes a desktop and goes there" '[ "$(count)" = 2 ] && [ "$(current)" = 2 ]'
chord $META $CTRL -- $F4; sleep 0.5
check "Meta+Ctrl+F4 closes it again; the windows are still there" '[ "$(count)" = 1 ] && dump && [ -n "$(geo Blue)" ]'
check "the desktops are in one row and do not wrap around" '[ "$(kread Desktops Rows)" = 1 ] && [ "$(kread Windows RollOverDesktops)" = false ]'
fi

if [ "$SCENARIO" = wide ]; then
# ======================================================================================
inp move 400 400; win Left "#2060c0" 700 500
inp move 2400 400; inp wait 100
win Orange "#d07020" 500 400
win Green "#208040" 600 300
dump
check "two screens: the windows opened on the screen with the pointer" '[ "$(field Green output)" != "$(field Left output)" ]'
note "Left on $(field Left output) at $(geo Left); Green on $(field Green output) at $(geo Green)"
open_flyout; sleep 0.3; shot flyout-wide
L=0
for layout in halves wide-left thirds half-stack quarters wide-middle; do
    L=$((L+1))
    case $layout in thirds|wide-middle) ;; *) [ $L != 1 ] && continue ;; esac
    Z=0
    while read -r fx fy fw fh; do
        Z=$((Z+1))
        effect_active rebreeze-snap || open_flyout
        eval "key \$K$L \$K$Z"; sleep 0.25
        effect_active rebreeze-snap && key $ESC; closed
        expect_geo "second screen, $layout, area $Z" Green "$(zone 1920 0 1920 1080 $fx $fy $fw $fh)"
    done < <(layout_zones $layout)
done
# the assist brings a window over from the other screen
open_flyout; key $K1 $K1; sleep 0.6
check "the assist is offered on the second screen" 'effect_active rebreeze-snap'
shot assist-wide
key $RIGHT; key $ENTER; sleep 0.5; closed
dump
note "after the assist: Left $(geo Left) on $(field Left output), Orange $(geo Orange)"
check "the second window offered (arrow right, Return) fills the right half of the second screen" \
    '[ "$(geo Left)" = "$(zone 1920 0 1920 1080 0.5 0 0.5 1)" ] || [ "$(geo Orange)" = "$(zone 1920 0 1920 1080 0.5 0 0.5 1)" ]'
# the bar on the first screen: drag a window over and to its top edge
drag Green 1000 400 960 60 960 30
dump; set -- $(geo rebreeze-snap-bar); g4 rebreeze-snap-bar
check "the bar shows on the screen the pointer is on (the first one)" '[ -n "$g3" ] && [ $(( g1 + g3 / 2 )) -ge 940 ] && [ $(( g1 + g3 / 2 )) -le 980 ]'
if [ $# = 4 ]; then
    th=$(awk 'BEGIN{print int(88 * 1080 / 1920 + 0.5)}')
    left=$(( $1 + ($3 - (6 * 88 + 5 * 10)) / 2 )); top=$(( $2 + ($4 - th) / 2 ))
    # the sixth picture (wide-middle), its middle area
    inp move $(( left + 5 * 98 + 44 )) $(( top + th / 2 )); inp wait 300
    shot bar-wide
    drop; sleep 0.5; effect_active rebreeze-snap && key $ESC; closed
    expect_geo "dropped on the wide middle of the first screen" Green "$(zone 0 0 1920 1080 0.25 0 0.5 1)"
else
    drop
fi
fi

if [ "$SCENARIO" = scaled ]; then
# ======================================================================================
win Blue "#2060c0" 700 500 org.kde.dolphin
win Orange "#d07020" 500 400 org.kde.konsole
win Green "#208040" 600 300 org.kde.kate
open_flyout; sleep 0.3; shot flyout-light-200
check "200 %: the flyout opens" 'effect_active rebreeze-snap'
key $K1 $K2; sleep 0.5
shot assist-light-200
effect_active rebreeze-snap && key $ESC; closed
expect_geo "200 %: the right half in logical pixels" Green "$(zone 0 0 $SW $SH 0.5 0 0.5 1)"
open_flyout; key $K4 $K3; sleep 0.3; effect_active rebreeze-snap && key $ESC; closed
expect_geo "200 %: the lower left quarter" Green "$(zone 0 0 $SW $SH 0 0.5 0.5 0.5)"
for i in 1 2 3; do win "W$i" "#70${i}0a0" 420 300; done
inp key $ALT 1; inp wait 40; key $TAB; sleep 0.8
dump; g4 rebreeze-switcher
shot switcher-light-200
check "200 %: the switcher with six windows stays inside the screen (is ${g3:-?}x${g4:-?} of ${SW}x$SH)" \
    '[ -n "$g4" ] && [ "$g1" -ge 0 ] && [ "$g2" -ge 0 ] && [ $(( g1 + g3 )) -le $SW ] && [ $(( g2 + g4 )) -le $SH ]'
key $TAB; inp key $ALT 0; sleep 0.4
dump; check "200 %: the switcher switches" '[ -z "$(geo rebreeze-switcher)" ] && [ -n "$(active)" ]'
fi

# ---- 9. switching off gives everything back, and unloads cleanly -------------------------
( cd "$REPO" && bash ./windows.sh disable ) >"$TMP/disable.log" 2>&1
check "windows.sh disable runs" '[ $? = 0 ]'
sleep 0.4
check "the snap effect is unloaded" '! loaded rebreeze-snap'
note "after disable: layout=$(kread TabBox LayoutName) corner=$(kread Effect-overview BorderActivate) rows=$(kread Desktops Rows) snap=$(kread Plugins rebreeze-snapEnabled) desktops=$(kread Plugins rebreeze-desktopsEnabled) highlight=$(kread TabBox HighlightWindows) roll=$(kread Windows RollOverDesktops)"
check "the settings from before are back (switcher layout, hot corner, rows, plugins)" \
    '[ "$(kread TabBox LayoutName)" = compact ] && [ "$(kread Effect-overview BorderActivate)" = 7 ] && [ "$(kread Desktops Rows 1)" = 1 ] && [ -z "$(kread Plugins rebreeze-snapEnabled)" ] && [ -z "$(kread Plugins rebreeze-desktopsEnabled)" ] && [ -z "$(kread TabBox HighlightWindows)" ]'
check "Meta+Tab walks through the windows again" \
    'dbus-send --session --print-reply --dest=org.kde.kglobalaccel /kglobalaccel org.kde.KGlobalAccel.shortcut "array:string:kwin,Walk Through Windows,KWin,Walk Through Windows" | grep -q "int32 285212673" && ! dbus-send --session --print-reply --dest=org.kde.kglobalaccel /kglobalaccel org.kde.KGlobalAccel.shortcut "array:string:kwin,Overview,KWin,Toggle Overview" | grep -q "int32 285212673"'
shortcut "ReBreeze Snap Layouts"; sleep 0.3
check "the shortcut does nothing any more" '! effect_active rebreeze-snap'
check "KWin is still running" 'kill -0 $KWIN 2>/dev/null'
# nothing of ours complained
grep -E "rebreeze-snap|tabbox/rebreeze|rebreeze-desktops" "$TMP/kwin.log" | grep -v "RBDUMP" | grep -i -E "error|warn|undefined|null|cannot|unable" >"$TMP/complaints.log"
check "KWin's log has no complaint about the ReBreeze parts" '[ ! -s "$TMP/complaints.log" ]'
[ -s "$TMP/complaints.log" ] && head -8 "$TMP/complaints.log" | cut -c1-240 | sed 's/^/     kwin: /'
( cd "$REPO" && bash ./windows.sh uninstall ) >"$TMP/uninstall.log" 2>&1
check "windows.sh uninstall removes the parts and its own state" \
    '[ ! -e "$XDG_DATA_HOME/kwin/effects/rebreeze-snap" ] && [ ! -e "$XDG_DATA_HOME/kwin/tabbox/rebreeze" ] && [ ! -e "$XDG_DATA_HOME/kwin/scripts/rebreeze-desktops" ] && [ ! -e "$XDG_DATA_HOME/rebreeze-windows" ]'

exec 3>&-
kill $KWIN 2>/dev/null
wait $KWIN 2>/dev/null
echo "$pass passed, $fail failed"
[ $fail = 0 ]
exit
}
