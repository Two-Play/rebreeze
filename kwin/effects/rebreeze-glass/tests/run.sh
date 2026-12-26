#!/bin/bash
# Tests the ReBreeze Glass effect in a throw-away session: a nested KWin
# without a window of its own (virtual screen, 1280x800), a private D-Bus
# session bus, private configuration, data, cache and runtime folders. The
# plugin is loaded from the build folder through a private plugin path;
# nothing is installed, the real desktop and its KWin are not touched.
#
#   kwin/effects/rebreeze-glass/tests/run.sh [build folder of the test build]
#   REBREEZE_TEST_OUT=folder …   keep the screenshots (test content only)
#   ./glass.sh test              builds the test build first
#
# What is checked, see docs/glass-effect.md:
#   - the effect loads, KWin's own blur leaves, and it comes back when the
#     effect is unloaded
#   - a see-through test window over a white, a black and a photo-like
#     backdrop, in the dark and the light scheme: the brightness of the
#     glass and the contrast of the text on it (WCAG, at least 4.5:1 against
#     the worst pixel)
#   - the overview and a thumbnail painted by an effect (thumbnail aside):
#     the window is not see-through there
#   - frames per second with KWin's blur, with the glass and without both
#
# Everything is inside one block that bash reads completely before it runs
# it (see apps/settings/tests/run.sh).
{
set -u
export LC_ALL=C.UTF-8   # numbers with a point, whatever the language of the session
HERE=$(cd "$(dirname "$0")" && pwd)
REPO=$(cd "$HERE/../../../.." && pwd)

if [ "${1:-}" != --inside ]; then
    BUILD=${1:-}
    if [ -z "$BUILD" ]; then
        cd "$REPO" || exit 2
        TOOLBOX=none PREFIX=none
        . tools/build.sh
        BUILD=$(rebreeze_test_build_dir glass)
    fi
    if [ ! -x "$BUILD/bin/glass-test-client" ] || [ ! -f "$BUILD/plugins/kwin/effects/plugins/rebreezeglass.so" ]; then
        echo "$BUILD is no test build of the effect (cmake -DREBREEZE_TEST_HOOKS=ON): run ./glass.sh test" >&2
        exit 2
    fi
    command -v kwin_wayland >/dev/null || { echo "kwin_wayland is not installed: nothing can be tested here" >&2; exit 2; }
    # the plugin only fits the KWin it was built for
    built=$(cat "$BUILD/kwin-version" 2>/dev/null)
    running=$(kwin_wayland --version 2>/dev/null | awk '{print $NF}')
    if [ "$built" != "$running" ]; then
        echo "The plugin was built for KWin $built, this is KWin $running: build it again (./glass.sh test)." >&2
        exit 2
    fi

    TMP=$(mktemp -d)
    # SAFETY (CLAUDE.md): a private D-Bus session can start its own
    # xdg-document-portal, which mounts a live view of the user's real
    # files at $XDG_RUNTIME_DIR/doc. A plain file "doc" keeps it from
    # mounting there, and the clean-up never crosses into a mount.
    mkdir -p "$TMP/runtime" "$TMP/config" "$TMP/data" "$TMP/cache" "$TMP/state" "$TMP/home" "$TMP/shots"
    chmod 700 "$TMP/runtime"
    : >"$TMP/runtime/doc"
    cleanup() {
        # only processes of this test: those with its runtime folder
        for p in $(pgrep -u "$(id -u)"); do
            [ "$p" != $$ ] && (tr '\0' '\n' <"/proc/$p/environ") 2>/dev/null | grep -qxF "XDG_RUNTIME_DIR=$TMP/runtime" && kill "$p" 2>/dev/null
        done
        fusermount3 -u -z "$TMP/runtime/doc" 2>/dev/null
        rm -rf --one-file-system "$TMP"
    }
    trap cleanup EXIT
    REAL_RUNTIME=${XDG_RUNTIME_DIR:-/run/user/$(id -u)}
    export GLASS_TMP="$TMP" GLASS_BUILD="$BUILD" GLASS_OUT="${REBREEZE_TEST_OUT:-}"
    export XDG_RUNTIME_DIR="$TMP/runtime" XDG_CONFIG_HOME="$TMP/config" XDG_DATA_HOME="$TMP/data" \
           XDG_CACHE_HOME="$TMP/cache" XDG_STATE_HOME="$TMP/state" HOME="$TMP/home"
    unset DBUS_SESSION_BUS_ADDRESS WAYLAND_DISPLAY DISPLAY XDG_CURRENT_DESKTOP KDE_FULL_SESSION
    dbus-run-session -- bash "$0" --inside
    rc=$?
    if [ -n "$GLASS_OUT" ]; then
        mkdir -p "$GLASS_OUT" && cp "$TMP"/shots/*.png "$TMP"/*.log "$GLASS_OUT"/ 2>/dev/null
    fi
    # the real document portal must still be there (CLAUDE.md)
    if [ -d "$REAL_RUNTIME" ] && ! findmnt -t fuse.portal "$REAL_RUNTIME/doc" >/dev/null 2>&1; then
        echo "WARNING: the document portal of the real session is not mounted at $REAL_RUNTIME/doc." >&2
        echo "         Repair: systemctl --user restart xdg-document-portal.service" >&2
    fi
    exit $rc
fi

# ---- inside the private session -----------------------------------------------
TMP=$GLASS_TMP
CLIENT="$GLASS_BUILD/bin/glass-test-client"
SHOTS="$TMP/shots"
pass=0; fail=0
ok()   { pass=$((pass+1)); echo "ok   $1"; }
bad()  { fail=$((fail+1)); echo "FAIL $1"; }
note() { echo "     $1"; }
# check "what" <awk condition over the probed values>
check() {
    if awk "BEGIN{exit !($2)}" </dev/null; then ok "$1"; else bad "$1  [$2]"; fi
}

scheme() {  # dark | light
    case "$1" in
        dark)  cp "$REPO/colors/ReBreezePetrol.colors" "$XDG_CONFIG_HOME/kdeglobals" ;;
        light) cp "$REPO/colors/ReBreezePetrolLight.colors" "$XDG_CONFIG_HOME/kdeglobals" ;;
    esac
    SCHEME=$1
    effects reconfigureEffect string:rebreezeglass >/dev/null 2>&1
}
effects() {  # a call to KWin's effects interface
    dbus-send --session --print-reply --dest=org.kde.KWin /Effects "org.kde.kwin.Effects.$1" "${@:2}" 2>&1
}
loaded() { effects isEffectLoaded "string:$1" | grep -q 'boolean true'; }
shortcut() {  # a global shortcut of KWin, by its name
    dbus-send --session --print-reply --dest=org.kde.kglobalaccel /component/kwin \
        org.kde.kglobalaccel.Component.invokeShortcut "string:$1" >/dev/null 2>&1
}

cat >"$XDG_CONFIG_HOME/kwinrc" <<EOF
[Plugins]
blurEnabled=true
rebreezeglassEnabled=false
thumbnailasideEnabled=true
[Windows]
Placement=Centered
[Effect-thumbnailaside]
Opacity=100
MaxWidth=320
[Effect-overview]
BorderActivate=9
EOF
cp "$REPO/colors/ReBreezePetrol.colors" "$XDG_CONFIG_HOME/kdeglobals"
SCHEME=dark

export QT_PLUGIN_PATH="$GLASS_BUILD/plugins${QT_PLUGIN_PATH:+:$QT_PLUGIN_PATH}"
export KWIN_SCREENSHOT_NO_PERMISSION_CHECKS=1 QT_QPA_PLATFORMTHEME=
export QT_LOGGING_RULES="kwin_effect_rebreezeglass.info=true"
kwin_wayland --virtual --width 1280 --height 800 --no-lockscreen --socket wayland-glass >"$TMP/kwin.log" 2>&1 &
KWIN=$!
for i in $(seq 1 100); do
    [ -S "$XDG_RUNTIME_DIR/wayland-glass" ] && effects isEffectLoaded string:blur >/dev/null 2>&1 && break
    sleep 0.1
done
if ! kill -0 $KWIN 2>/dev/null || [ ! -S "$XDG_RUNTIME_DIR/wayland-glass" ]; then
    echo "The nested KWin did not start:"; tail -20 "$TMP/kwin.log"
    exit 2
fi
export WAYLAND_DISPLAY=wayland-glass QT_QPA_PLATFORM=wayland
unset QT_PLUGIN_PATH QT_LOGGING_RULES

# without OpenGL there is no blur at all: say so instead of measuring nothing
SUPPORT=$(dbus-send --session --print-reply --dest=org.kde.KWin /KWin org.kde.KWin.supportInformation 2>/dev/null)
RENDERER=$(echo "$SUPPORT" | sed -n 's/^OpenGL renderer string: *//p' | head -1)
if ! echo "$SUPPORT" | grep -q '^Compositing Type: OpenGL'; then
    echo "The nested KWin does not composite with OpenGL (no GL on the virtual screen): the shaders cannot run, nothing was tested."
    echo "$SUPPORT" | grep -i -E 'compositing|opengl' | head
    kill $KWIN; exit 2
fi
SOFTWARE=no
echo "$SUPPORT" | grep -q -i -E 'llvmpipe|softpipe|software' && SOFTWARE=yes
echo "KWin $(kwin_wayland --version | awk '{print $NF}'), OpenGL renderer: ${RENDERER:-unknown} (software rendering: $SOFTWARE)"

PIDS=""
show() {  # show <backdrop> : the backdrop and the glass window over it
    "$CLIENT" backdrop "$1" >/dev/null 2>&1 &
    PIDS="$PIDS $!"
    sleep 0.6
    "$CLIENT" glass "$SCHEME" >/dev/null 2>&1 &
    PIDS="$PIDS $!"
}
hide() {
    [ -n "$PIDS" ] && kill $PIDS 2>/dev/null
    wait $PIDS 2>/dev/null
    PIDS=""
    sleep 0.3
}
# shoot <name> [area]: a screenshot and what is measured in it, as shell
# variables (found, x, y, width, height, glass, glass_min, glass_max,
# glass_top, glass_bottom, ink, contrast, beside)
shoot() {
    found=0
    "$CLIENT" shot "$SHOTS/$1.png" 2>>"$TMP/shot.log" || return 1
    eval "$("$CLIENT" probe "$SHOTS/$1.png" ${2:-} 2>>"$TMP/shot.log")"
    [ "$found" = 1 ]
}
# the same, waiting until the window is there and has settled
settle() {
    local last="" i
    for i in $(seq 1 40); do
        sleep 0.25
        if shoot "$@" && [ "$glass" = "$last" ]; then return 0; fi
        last=${glass:-}
    done
    [ "$found" = 1 ]
}
measured() { echo "glass $glass (min $glass_min, max $glass_max), text $ink, contrast $contrast:1"; }
# in the overview: only the windows below the search field, not the small pictures of the desktops
HEAP="0 180 1280 620"

# ---- 1. KWin's own blur: what it looks like today (before) ----------------------
check "KWin's blur is loaded at the start, the glass is not" "$(loaded blur && ! loaded rebreezeglass && echo 1 || echo 0)"
show white
if settle stock-dark-white; then
    note "KWin's blur, dark scheme over white: $(measured)"
    STOCK_WHITE=$contrast
else
    bad "the test window was not found with KWin's blur"
fi
hide
show photo; settle stock-dark-photo && note "KWin's blur, dark scheme over the photo: $(measured)"
shortcut Overview; sleep 1.5
if shoot stock-overview "$HEAP"; then
    note "KWin's blur in the overview: glass $glass_top, beside the window $beside (the same: see-through)"
    STOCK_OVERVIEW=$(awk "BEGIN{d=$glass_top-$beside; print (d<0?-d:d)}")
else
    note "KWin's blur in the overview: the window was not found"
fi
shortcut Overview; sleep 1
hide

# ---- 2. the glass takes over ------------------------------------------------------------
effects loadEffect string:rebreezeglass >"$TMP/load.log"
check "the effect loads from the build folder" "$(grep -q 'boolean true' "$TMP/load.log" && loaded rebreezeglass && echo 1 || echo 0)"
if ! loaded rebreezeglass; then
    echo "The effect did not load:"; grep -i -E 'rebreezeglass|plugin|effect' "$TMP/kwin.log" | tail -10
    kill $KWIN; echo "$pass passed, $((fail)) failed"; exit 1
fi
sleep 0.5
check "KWin's blur was unloaded by the glass" "$(loaded blur && echo 0 || echo 1)"

# ---- 3. the colour of the glass and the contrast of the text -----------------------------
for s in dark light; do
    scheme $s
    for b in white black photo; do
        show $b
        if settle glass-$s-$b; then
            note "$s scheme over $b: $(measured)"
            check "$s scheme over $b: text contrast at least 4.5:1 (is $contrast)" "$contrast >= 4.5"
            case $s-$b in
                dark-white)  check "dark glass over white stays dark (brightest pixel $glass_max of 255)" "$glass_max <= 110"
                             [ -n "${STOCK_WHITE:-}" ] && note "the same with KWin's blur had a contrast of $STOCK_WHITE:1" ;;
                light-black) check "light glass over black stays light (darkest pixel $glass_min of 255)" "$glass_min >= 150" ;;
            esac
        else
            bad "$s scheme over $b: the test window was not found"
        fi
        hide
    done
done

# what is behind still shows, blurred: white above, black below
scheme dark
show split
if settle glass-dark-split; then
    check "the glass shows the backdrop: lighter over white ($glass_top) than over black ($glass_bottom)" "$glass_top > $glass_bottom + 8"
    LIVE_TOP=$glass_top; LIVE_BOTTOM=$glass_bottom
else
    bad "split backdrop: the test window was not found"
fi

# ---- 4. the overview: not see-through -----------------------------------------------------
shortcut Overview; sleep 1.5
if shoot glass-overview "$HEAP"; then
    # measured in the strip at the top: the overview lays the window's icon over the rest
    note "overview: window at $x,$y ${width}x$height, glass $glass_top (min $glass_top_min, max $glass_top_max), text $ink, contrast $contrast_top:1, beside the window $beside"
    check "overview: the window is not see-through (glass $glass_top, beside it $beside)" "($glass_top - $beside > 12) || ($beside - $glass_top > 12)"
    check "overview: text contrast at least 4.5:1 (is $contrast_top)" "$contrast_top >= 4.5"
    check "overview: the plate is the right way up (top $glass_top, bottom $glass_bottom)" "$glass_top > $glass_bottom + 4"
    [ -n "${STOCK_OVERVIEW:-}" ] && note "with KWin's blur the glass differed from what is beside it by $STOCK_OVERVIEW"
else
    bad "overview: the test window was not found (did the overview open?)"
fi
shortcut Overview; sleep 1
if settle glass-after-overview; then
    check "after the overview the live blur is back (top $glass_top, bottom $glass_bottom)" "$glass_top > $glass_bottom + 8"
else
    bad "after the overview: the test window was not found"
fi
hide

# light glass in the overview: light, whatever the overview paints behind
scheme light
show black
settle glass-light-black-2 >/dev/null
shortcut Overview; sleep 1.5
if shoot glass-overview-light "$HEAP"; then
    note "overview, light scheme: glass $glass_top (min $glass_top_min, max $glass_top_max), text $ink, contrast $contrast_top:1"
    check "overview, light scheme: the glass stays light (darkest pixel $glass_top_min)" "$glass_top_min >= 150"
    check "overview, light scheme: text contrast at least 4.5:1 (is $contrast_top)" "$contrast_top >= 4.5"
else
    bad "overview, light scheme: the test window was not found"
fi
shortcut Overview; sleep 1
hide

# ---- 5. a window painted transformed by an effect (thumbnail aside) -----------------------
scheme dark
show white
settle glass-dark-white-2 >/dev/null
shortcut ToggleCurrentThumbnail; sleep 1
# the thumbnail sits in the lower right corner, the window in the middle
if shoot glass-thumbnail "965 400 315 400"; then
    note "thumbnail: at $x,$y ${width}x$height, $(measured)"
    check "thumbnail: dark glass over white, not see-through (brightest pixel $glass_max)" "$glass_max <= 110"
    check "thumbnail: text contrast at least 4.5:1 (is $contrast)" "$contrast >= 4.5"
else
    bad "thumbnail aside: the thumbnail was not found"
fi
shortcut ToggleCurrentThumbnail
hide

# ---- 6. cost: frames per second of a moving backdrop under the glass window ---------------
# the backdrop opens above the glass window: lower it by showing the glass again
fps_run() {
    "$CLIENT" backdrop anim 5 >"$TMP/fps.out" 2>/dev/null &
    local b=$!
    sleep 0.6
    "$CLIENT" glass dark >/dev/null 2>&1 &
    local g=$!
    wait $b
    kill $g 2>/dev/null; wait $g 2>/dev/null
    sed -n 's/^fps=//p' "$TMP/fps.out"
}
FPS_GLASS=$(fps_run)
effects unloadEffect string:rebreezeglass >/dev/null
sleep 0.3
FPS_NONE=$(fps_run)

# ---- 7. unloading: KWin's blur comes back ----------------------------------------------------
check "the effect unloads" "$(loaded rebreezeglass && echo 0 || echo 1)"
effects loadEffect string:blur >/dev/null
sleep 0.3
check "KWin's blur loads again" "$(loaded blur && echo 1 || echo 0)"
check "KWin is still running" "$(kill -0 $KWIN 2>/dev/null && echo 1 || echo 0)"
FPS_STOCK=$(fps_run)
show white
if settle stock-again; then
    check "KWin's blur paints again: the glass over white is bright (is $glass)" "$glass > 150"
else
    bad "after unloading: the test window was not found"
fi
hide
note "frames per second, moving backdrop under the 640x400 glass window (renderer: ${RENDERER:-unknown}):"
note "  without blur ${FPS_NONE:-?}, KWin's blur ${FPS_STOCK:-?}, ReBreeze Glass ${FPS_GLASS:-?}"
check "the glass keeps at least 80 % of the frame rate of KWin's blur" "${FPS_GLASS:-0} >= 0.8 * ${FPS_STOCK:-1}"

# loading it again next to KWin's blur and unloading: twice, no crash
effects loadEffect string:rebreezeglass >/dev/null; sleep 0.4
effects unloadEffect string:rebreezeglass >/dev/null; sleep 0.2
check "KWin survives loading and unloading again" "$(kill -0 $KWIN 2>/dev/null && echo 1 || echo 0)"
grep -i -E 'rebreezeglass|Failed to (load|allocate|create|map)' "$TMP/kwin.log" | grep -v -i 'unloading KWin' | head -5 | sed 's/^/     kwin: /'

kill $KWIN 2>/dev/null
wait $KWIN 2>/dev/null
echo "$pass passed, $fail failed"
[ $fail = 0 ]
exit
}
