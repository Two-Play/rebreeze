#!/usr/bin/env bash
# ReBreeze window management (docs/windows.md): snap layouts, the window
# switcher and the set-up of the overview and the virtual desktops.
#
#   ./windows.sh install             copy the parts to ~/.local/share/kwin;
#                                    switches nothing on
#   ./windows.sh enable [part …]     install and switch on; without a part: all
#   ./windows.sh disable [part …]    switch off and give back what was set before
#   ./windows.sh status
#   ./windows.sh uninstall           disable everything and remove the parts
#   ./windows.sh test                kwin/tests/windows/run.sh (a throw-away
#                                    session, nothing is installed)
#
# Parts:
#   snap       snap layouts: Meta+Z, dragging a window to the top edge, snap
#              assist (the KWin effect kwin/rebreeze-snap)
#   switcher   the window switcher (Alt+Tab) in the ReBreeze look
#              (kwin/tabbox/rebreeze; kwinrc [TabBox])
#   overview   overview and virtual desktops as on Windows 11: Meta+Tab opens
#              the overview, desktops in one row without wrapping around, no
#              hot corner, Meta+Ctrl+D / Meta+Ctrl+F4 make and close a desktop
#              (kwin/rebreeze-desktops; kwinrc, KWin's shortcuts)
#
# Every setting that "enable" changes is written down first
# (~/.local/share/rebreeze-windows/previous) and "disable" puts it back.
set -euo pipefail
cd "$(dirname "$(readlink -f "$0")")"

DATA="${XDG_DATA_HOME:-$HOME/.local/share}"
STATE="$DATA/rebreeze-windows"
PREVIOUS="$STATE/previous"
PARTS=(snap switcher overview)

# Qt key codes: Meta+Tab, Meta+Shift+Tab and Meta+Shift+Backtab
META_TAB=285212673
META_SHIFT_TAB=318767105
META_SHIFT_BACKTAB=318767106

kwin_call() { dbus-send --session --print-reply --dest=org.kde.KWin "$@" 2>/dev/null; }
reconfigure() { kwin_call /KWin org.kde.KWin.reconfigure >/dev/null || true; }
kwin_runs() { kwin_call /KWin org.kde.KWin.currentDesktop >/dev/null; }
# KWin finds packages through KPackage, which keeps its list of packages for
# 30 seconds: a package installed a moment ago may not be seen at once.
# patiently <command …>: try for up to 36 seconds; fails at once when KWin is not running
patiently() {
    local i
    kwin_runs || return 1
    for i in $(seq 1 18); do
        "$@" && return 0
        [[ $i == 1 ]] && echo "  (waiting until KWin sees the new package, up to half a minute)"
        sleep 2
    done
    return 1
}
snap_loaded() {
    kwin_call /Effects org.kde.kwin.Effects.loadEffect string:rebreeze-snap >/dev/null
    kwin_call /Effects org.kde.kwin.Effects.isEffectLoaded string:rebreeze-snap | grep -q 'boolean true'
}
desktops_loaded() {
    kwin_call /Scripting org.kde.kwin.Scripting.start >/dev/null
    kwin_call /Scripting org.kde.kwin.Scripting.isScriptLoaded string:rebreeze-desktops | grep -q 'boolean true'
}

# ---- what was set before ---------------------------------------------------------
# remember <part> <file> <group> <key>: once per key, until "disable" puts it back
remember() {
    local part=$1 file=$2 group=$3 key=$4 was
    [[ "$(kreadconfig6 --file "$PREVIOUS" --group "$part" --group "$file" --group "$group" --key "$key.saved" --default false)" == true ]] && return 0
    mkdir -p "$STATE"
    was=$(kreadconfig6 --file "$file" --group "$group" --key "$key" --default __rebreeze_unset__)
    if [[ "$was" == __rebreeze_unset__ ]]; then
        kwriteconfig6 --file "$PREVIOUS" --group "$part" --group "$file" --group "$group" --key "$key.had" false
    else
        kwriteconfig6 --file "$PREVIOUS" --group "$part" --group "$file" --group "$group" --key "$key.had" true
        kwriteconfig6 --file "$PREVIOUS" --group "$part" --group "$file" --group "$group" --key "$key" "$was"
    fi
    kwriteconfig6 --file "$PREVIOUS" --group "$part" --group "$file" --group "$group" --key "$key.saved" true
}
# set <part> <file> <group> <key> <value>: remember, then write
setting() {
    remember "$1" "$2" "$3" "$4"
    kwriteconfig6 --file "$2" --group "$3" --key "$4" "$5"
}
# give_back <part> <file> <group> <key>
give_back() {
    local part=$1 file=$2 group=$3 key=$4
    [[ "$(kreadconfig6 --file "$PREVIOUS" --group "$part" --group "$file" --group "$group" --key "$key.saved" --default false)" == true ]] || return 0
    if [[ "$(kreadconfig6 --file "$PREVIOUS" --group "$part" --group "$file" --group "$group" --key "$key.had" --default false)" == true ]]; then
        kwriteconfig6 --file "$file" --group "$group" --key "$key" \
            "$(kreadconfig6 --file "$PREVIOUS" --group "$part" --group "$file" --group "$group" --key "$key")"
    else
        kwriteconfig6 --file "$file" --group "$group" --key "$key" --delete
    fi
    for k in "$key" "$key.had" "$key.saved"; do
        kwriteconfig6 --file "$PREVIOUS" --group "$part" --group "$file" --group "$group" --key "$k" --delete
    done
}
is_on() { [[ "$(kreadconfig6 --file "$PREVIOUS" --group "$1" --key Enabled --default false)" == true ]]; }
mark() {
    mkdir -p "$STATE"
    if [[ "$2" == true ]]; then
        kwriteconfig6 --file "$PREVIOUS" --group "$1" --key Enabled true
    else
        kwriteconfig6 --file "$PREVIOUS" --group "$1" --key Enabled --delete
    fi
}

# ---- KWin's shortcuts (the shortcut service inside KWin) ----------------------------
# keys_of <action> <its name as shown>: the key codes, space separated; fails when the service does not answer
keys_of() {
    local out
    out=$(dbus-send --session --print-reply --dest=org.kde.kglobalaccel /kglobalaccel org.kde.KGlobalAccel.shortcut \
              "array:string:kwin,$1,KWin,$2" 2>/dev/null) || return 1
    echo "$out" | awk '/int32/{printf "%s ", $2}' | sed 's/ $//'
}
# set_keys <action> <its name as shown> <key codes, space separated>
set_keys() {
    local list=${3// /,}
    # an empty list cannot be written with dbus-send: 0 is "no key"
    dbus-send --session --print-reply --dest=org.kde.kglobalaccel /kglobalaccel org.kde.KGlobalAccel.setForeignShortcut \
        "array:string:kwin,$1,KWin,$2" "array:int32:${list:-0}" >/dev/null 2>&1
}
without() {  # without "<keys>" <key> …
    local keep=() k drop
    for k in $1; do
        drop=0
        for d in "${@:2}"; do [[ "$k" == "$d" ]] && drop=1; done
        [[ $drop == 0 && "$k" != 0 ]] && keep+=("$k")
    done
    echo "${keep[*]:-}"
}

# ---- installing -----------------------------------------------------------------------
package() {  # package <type> <folder>
    kpackagetool6 --type "$1" --upgrade "$2" >/dev/null 2>&1 || kpackagetool6 --type "$1" --install "$2" >/dev/null
}
install_parts() {
    command -v kpackagetool6 >/dev/null || { echo "Missing: kpackagetool6" >&2; exit 1; }
    package KWin/Effect kwin/rebreeze-snap
    package KWin/WindowSwitcher kwin/tabbox/rebreeze
    package KWin/Script kwin/rebreeze-desktops
    # German texts, installed per user (English is the source language)
    if command -v msgfmt >/dev/null 2>&1; then
        mkdir -p "$DATA/locale/de/LC_MESSAGES"
        msgfmt -o "$DATA/locale/de/LC_MESSAGES/rebreeze-windows.mo" translations/de/LC_MESSAGES/rebreeze-windows.po
    else
        echo "  Note: msgfmt (gettext) is missing – the texts stay in English."
    fi
}

# ---- the parts ---------------------------------------------------------------------------
enable_snap() {
    setting snap kwinrc Plugins rebreeze-snapEnabled true
    mark snap true
    if patiently snap_loaded; then
        echo "• Snap layouts are on: Meta+Z, or drag a window to the top edge"
    else
        echo "• Snap layouts are switched on; KWin loads them after signing in again"
    fi
}
disable_snap() {
    kwin_call /Effects org.kde.kwin.Effects.unloadEffect string:rebreeze-snap >/dev/null || true
    give_back snap kwinrc Plugins rebreeze-snapEnabled
    mark snap false
    echo "• Snap layouts are off"
}

enable_switcher() {
    setting switcher kwinrc TabBox LayoutName rebreeze
    # the pictures in the switcher show the windows: no need to hide all others meanwhile
    setting switcher kwinrc TabBox HighlightWindows false
    mark switcher true
    reconfigure
    echo "• Window switcher: the ReBreeze layout (Alt+Tab)"
}
disable_switcher() {
    give_back switcher kwinrc TabBox LayoutName
    give_back switcher kwinrc TabBox HighlightWindows
    mark switcher false
    reconfigure
    echo "• Window switcher: back to what was set before"
}

enable_overview() {
    setting overview kwinrc Plugins rebreeze-desktopsEnabled true
    # desktops in one row, the last one does not lead back to the first
    setting overview kwinrc Desktops Rows 1
    setting overview kwinrc Windows RollOverDesktops false
    # no hot corner for the overview (9 is "no screen edge")
    setting overview kwinrc Effect-overview BorderActivate 9
    reconfigure
    kwin_call /VirtualDesktopManager org.freedesktop.DBus.Properties.Set string:org.kde.KWin.VirtualDesktopManager \
        string:rows variant:uint32:1 >/dev/null || true
    patiently desktops_loaded || echo "  Note: KWin loads the desktop shortcuts after signing in again"
    kwin_call /Effects org.kde.kwin.Effects.reconfigureEffect string:overview >/dev/null || true
    # Meta+Tab opens the overview instead of walking through the windows (Alt+Tab keeps doing that)
    local overview walk back
    if overview=$(keys_of Overview "Toggle Overview") && walk=$(keys_of "Walk Through Windows" "Walk Through Windows") \
       && back=$(keys_of "Walk Through Windows (Reverse)" "Walk Through Windows (Reverse)") && [[ -n "$overview$walk" ]]; then
        if [[ "$(kreadconfig6 --file "$PREVIOUS" --group overview --key ShortcutsSaved --default false)" != true ]]; then
            kwriteconfig6 --file "$PREVIOUS" --group overview --key Overview "$overview"
            kwriteconfig6 --file "$PREVIOUS" --group overview --key Walk "$walk"
            kwriteconfig6 --file "$PREVIOUS" --group overview --key WalkReverse "$back"
            kwriteconfig6 --file "$PREVIOUS" --group overview --key ShortcutsSaved true
        fi
        set_keys "Walk Through Windows" "Walk Through Windows" "$(without "$walk" $META_TAB)"
        set_keys "Walk Through Windows (Reverse)" "Walk Through Windows (Reverse)" "$(without "$back" $META_SHIFT_TAB $META_SHIFT_BACKTAB)"
        set_keys Overview "Toggle Overview" "$(without "$overview" $META_TAB) $META_TAB"
        echo "• Overview: Meta+Tab opens it; desktops in one row; Meta+Ctrl+D and Meta+Ctrl+F4 make and close a desktop"
    else
        echo "• Overview: desktops in one row; Meta+Ctrl+D and Meta+Ctrl+F4 make and close a desktop"
        echo "  KWin's shortcuts could not be reached: Meta+Tab was not changed (run this again inside the Plasma session)"
    fi
    mark overview true
}
disable_overview() {
    kwin_call /Scripting org.kde.kwin.Scripting.unloadScript string:rebreeze-desktops >/dev/null || true
    give_back overview kwinrc Plugins rebreeze-desktopsEnabled
    local rows_saved
    rows_saved=$(kreadconfig6 --file "$PREVIOUS" --group overview --group kwinrc --group Desktops --key Rows --default "")
    give_back overview kwinrc Desktops Rows
    give_back overview kwinrc Windows RollOverDesktops
    give_back overview kwinrc Effect-overview BorderActivate
    reconfigure
    if [[ "$rows_saved" =~ ^[0-9]+$ ]]; then
        kwin_call /VirtualDesktopManager org.freedesktop.DBus.Properties.Set string:org.kde.KWin.VirtualDesktopManager \
            string:rows "variant:uint32:$rows_saved" >/dev/null || true
    fi
    kwin_call /Effects org.kde.kwin.Effects.reconfigureEffect string:overview >/dev/null || true
    if [[ "$(kreadconfig6 --file "$PREVIOUS" --group overview --key ShortcutsSaved --default false)" == true ]]; then
        if set_keys Overview "Toggle Overview" "$(kreadconfig6 --file "$PREVIOUS" --group overview --key Overview)" \
           && set_keys "Walk Through Windows" "Walk Through Windows" "$(kreadconfig6 --file "$PREVIOUS" --group overview --key Walk)" \
           && set_keys "Walk Through Windows (Reverse)" "Walk Through Windows (Reverse)" "$(kreadconfig6 --file "$PREVIOUS" --group overview --key WalkReverse)"; then
            for k in Overview Walk WalkReverse ShortcutsSaved; do
                kwriteconfig6 --file "$PREVIOUS" --group overview --key "$k" --delete
            done
        else
            echo "  KWin's shortcuts could not be reached: Meta+Tab still opens the overview (run this again inside the Plasma session)"
        fi
    fi
    mark overview false
    echo "• Overview and desktops: back to what was set before"
}

parts_from() {  # the parts named on the command line, or all
    if [[ $# -eq 0 ]]; then
        echo "${PARTS[@]}"
        return
    fi
    for p in "$@"; do
        case "$p" in
            snap|switcher|overview) ;;
            *) echo "Unknown part: $p (snap, switcher, overview)" >&2; exit 1 ;;
        esac
    done
    echo "$@"
}
need_config_tools() {
    for cmd in kreadconfig6 kwriteconfig6; do
        command -v "$cmd" >/dev/null || { echo "Missing: $cmd" >&2; exit 1; }
    done
}

case "${1:-}" in
    install)
        install_parts
        echo "• Installed: snap layouts, window switcher, desktop shortcuts (switch them on with: ./windows.sh enable)"
        ;;
    enable)
        need_config_tools
        chosen=$(parts_from "${@:2}")
        install_parts
        for p in $chosen; do "enable_$p"; done
        ;;
    disable)
        need_config_tools
        chosen=$(parts_from "${@:2}")
        for p in $chosen; do
            if is_on "$p"; then "disable_$p"; else echo "• $p was not switched on by this script: nothing to give back"; fi
        done
        ;;
    status)
        need_config_tools
        for p in "${PARTS[@]}"; do
            is_on "$p" && echo "$p: on" || echo "$p: off"
        done
        echo "window switcher layout (kwinrc): $(kreadconfig6 --file kwinrc --group TabBox --key LayoutName --default thumbnail_grid)"
        if out=$(kwin_call /Effects org.kde.kwin.Effects.isEffectLoaded string:rebreeze-snap); then
            echo "$out" | grep -q 'boolean true' && echo "loaded now: snap layouts" || echo "loaded now: no snap layouts"
        else
            echo "loaded now: unknown (KWin does not answer)"
        fi
        ;;
    uninstall)
        need_config_tools
        for p in "${PARTS[@]}"; do
            if is_on "$p"; then "disable_$p"; fi
        done
        # the settings app can switch the snap layouts on by itself: nothing may point at a removed effect
        kwin_call /Effects org.kde.kwin.Effects.unloadEffect string:rebreeze-snap >/dev/null || true
        kwriteconfig6 --file kwinrc --group Plugins --key rebreeze-snapEnabled --delete
        kpackagetool6 --type KWin/Effect --remove rebreeze-snap >/dev/null 2>&1 || true
        kpackagetool6 --type KWin/WindowSwitcher --remove rebreeze >/dev/null 2>&1 || true
        kpackagetool6 --type KWin/Script --remove rebreeze-desktops >/dev/null 2>&1 || true
        rm -f "$DATA/locale/de/LC_MESSAGES/rebreeze-windows.mo"
        # only the state file of this script, and its folder when that is empty then
        if [[ -f "$PREVIOUS" ]] && ! grep -q '=' "$PREVIOUS"; then rm -f "$PREVIOUS"; fi
        rmdir "$STATE" 2>/dev/null || true
        echo "• Snap layouts, window switcher and desktop shortcuts removed"
        ;;
    test)
        exec kwin/tests/windows/run.sh "${@:2}"
        ;;
    *) sed -n '2,25p' "$0"; exit 1 ;;
esac
