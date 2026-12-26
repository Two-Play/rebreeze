#!/usr/bin/env bash
# ReBreeze Glass: ReBreeze's own blur for see-through windows and panels, a
# compiled KWin effect (kwin/effects/rebreeze-glass, docs/glass-effect.md).
#
#   ./glass.sh build       build the plugin in the toolbox
#   ./glass.sh install     build and install to ~/.local; refuses when the
#                          plugin does not fit this system's KWin
#   ./glass.sh enable      switch the effect on (now and at every sign-in)
#                          and KWin's own blur off, in one step
#   ./glass.sh disable     switch it off, KWin's blur comes back
#   ./glass.sh status      what is installed, for which KWin, what is loaded
#   ./glass.sh uninstall   disable and remove
#   ./glass.sh test        run kwin/effects/rebreeze-glass/tests/run.sh
#                          (a throw-away session, nothing is installed)
#
# After a KWin update the plugin has to be built again: ./glass.sh install
# (KWin's effect interface changes between versions; KWin refuses a plugin
# built for another one. Until then KWin's own blur is used, see
# rebreeze-glass-check.)
#
# Needs in the toolbox, next to what settings.sh lists:
#   kwin-devel libepoxy-devel libdrm-devel kdecoration-devel
set -euo pipefail
cd "$(dirname "$(readlink -f "$0")")"

TOOLBOX="${TOOLBOX:-rebreeze-dev}"
PREFIX="$HOME/.local"
CONF="${XDG_CONFIG_HOME:-$HOME/.config}"
. tools/build.sh
BUILD=$(rebreeze_build_dir glass)
SRC=kwin/effects/rebreeze-glass
EFFECT=rebreezeglass
STATE="$PREFIX/share/rebreeze-glass"
# KWin only looks for plugins in Qt's plugin paths: the session gets the
# folder in ~/.local through environment.d (after signing in again)
ENVFILE="$CONF/environment.d/rebreeze-glass.conf"
AUTOSTART="$CONF/autostart/rebreeze-glass-check.desktop"

kwin_version() { kwin_wayland --version 2>/dev/null | awk '{print $NF}'; }
kread()  { kreadconfig6 --file kwinrc --group "$1" --key "$2" --default "$3"; }
kwrite() { kwriteconfig6 --file kwinrc --group "$1" --key "$2" "${@:3}"; }
effects() { dbus-send --session --print-reply --dest=org.kde.KWin /Effects "org.kde.kwin.Effects.$1" "string:$2" 2>/dev/null; }
is_loaded() { effects isEffectLoaded "$1" | grep -q 'boolean true'; }
# the installed plugin file, from what the installation wrote down
installed_plugin() { sed -n 1p "$STATE/plugin" 2>/dev/null || true; }

# the plugin of a build folder fits the KWin of this system: the version it
# was built for, and it loads against the libraries that are installed
fits() {
    local built running
    built=$(cat "$1/kwin-version" 2>/dev/null || true)
    running=$(kwin_version)
    if [[ -z "$running" ]]; then
        echo "kwin_wayland was not found: is this a Plasma (Wayland) system?" >&2
        return 1
    fi
    if [[ "$built" != "$running" ]]; then
        echo "The plugin was built for KWin ${built:-?} (the kwin-devel of the toolbox \"$TOOLBOX\"), this system runs KWin $running." >&2
        echo "Bring both to the same version (toolbox: sudo dnf upgrade kwin-devel; or update the system), then: ./glass.sh install" >&2
        return 1
    fi
    if ! python3 -I -c 'import ctypes, os, sys; ctypes.CDLL(sys.argv[1], mode=os.RTLD_NOW)' "$1/plugins/kwin/effects/plugins/$EFFECT.so" 2>"$1/load-check.log"; then
        echo "The plugin does not load against this system's libraries (KWin $running):" >&2
        tail -1 "$1/load-check.log" >&2
        echo "The toolbox and the system have to carry the same KWin and Qt packages; then: ./glass.sh install" >&2
        return 1
    fi
}

build() { rebreeze_build "$SRC" "$BUILD"; }

case "${1:-}" in
    build)
        build
        echo "• built for KWin $(cat "$BUILD/kwin-version"): $BUILD/plugins/kwin/effects/plugins/$EFFECT.so"
        ;;
    install)
        build
        # never a plugin KWin would refuse or crash on
        fits "$BUILD" || exit 1
        rebreeze_install "$BUILD"
        plugin=$(grep "/kwin/effects/plugins/$EFFECT\.so\$" "$BUILD/install_manifest.txt" | head -1)
        mkdir -p "$STATE" "$(dirname "$ENVFILE")"
        echo "$plugin" >"$STATE/plugin"
        printf '# ReBreeze Glass, a KWin effect plugin (glass.sh)\nQT_PLUGIN_PATH=%s${QT_PLUGIN_PATH:+:$QT_PLUGIN_PATH}\n' \
            "${plugin%/kwin/effects/plugins/$EFFECT.so}" >"$ENVFILE"
        echo "• ReBreeze Glass installed for KWin $(cat "$STATE/kwin-version"): $plugin"
        if [[ "$(kread Plugins ${EFFECT}Enabled false)" == true ]]; then
            echo "  it is switched on; KWin loads the new build after signing in again"
        else
            echo "  switch it on with: ./glass.sh enable"
        fi
        ;;
    enable)
        plugin=$(installed_plugin)
        if [[ -z "$plugin" || ! -f "$plugin" ]]; then
            echo "ReBreeze Glass is not installed: ./glass.sh install" >&2
            exit 1
        fi
        if [[ "$(cat "$STATE/kwin-version" 2>/dev/null)" != "$(kwin_version)" ]]; then
            echo "The installed plugin is for KWin $(cat "$STATE/kwin-version" 2>/dev/null), this system runs KWin $(kwin_version): ./glass.sh install" >&2
            exit 1
        fi
        # KWin's blur as it was, for the way back (the first time only)
        if [[ "$(kread Effect-$EFFECT PreviousBlurSaved false)" != true ]]; then
            kwrite Effect-$EFFECT PreviousBlurEnabled --type bool "$(kread Plugins blurEnabled true)"
            kwrite Effect-$EFFECT PreviousBlurSaved --type bool true
        fi
        # both in one step: two blurs at once would blur twice
        kwrite Plugins blurEnabled --type bool false
        kwrite Plugins ${EFFECT}Enabled --type bool true
        mkdir -p "$(dirname "$AUTOSTART")"
        printf '[Desktop Entry]\nType=Application\nName=ReBreeze Glass check\nExec=%s\nNoDisplay=true\nX-KDE-autostart-phase=2\n' \
            "$PREFIX/bin/rebreeze-glass-check" >"$AUTOSTART"
        # now, if the running KWin already knows the plugin folder; the
        # effect unloads KWin's blur itself
        if effects loadEffect $EFFECT | grep -q 'boolean true'; then
            effects unloadEffect blur >/dev/null || true
            echo "• ReBreeze Glass is on; KWin's own blur is off"
        else
            echo "• ReBreeze Glass is switched on; KWin loads it after signing in again"
            echo "  (until then KWin's own blur stays as it is in this session)"
        fi
        ;;
    disable)
        previous=true
        if [[ "$(kread Effect-$EFFECT PreviousBlurSaved false)" == true ]]; then
            previous=$(kread Effect-$EFFECT PreviousBlurEnabled true)
        fi
        kwrite Plugins ${EFFECT}Enabled --type bool false
        kwrite Plugins blurEnabled --type bool "$previous"
        kwriteconfig6 --file kwinrc --group Effect-$EFFECT --key PreviousBlurEnabled --delete
        kwriteconfig6 --file kwinrc --group Effect-$EFFECT --key PreviousBlurSaved --delete
        rm -f "$AUTOSTART"
        effects unloadEffect $EFFECT >/dev/null || true
        if [[ "$previous" == true ]]; then
            effects loadEffect blur >/dev/null || true
            echo "• ReBreeze Glass is off; KWin's own blur is back"
        else
            echo "• ReBreeze Glass is off (KWin's own blur was off before and stays off)"
        fi
        ;;
    status)
        plugin=$(installed_plugin)
        if [[ -n "$plugin" && -f "$plugin" ]]; then
            echo "installed: $plugin (for KWin $(cat "$STATE/kwin-version" 2>/dev/null || echo "?"))"
        else
            echo "installed: no"
        fi
        echo "KWin of this system: $(kwin_version)"
        if [[ -n "$plugin" && -f "$plugin" && "$(cat "$STATE/kwin-version" 2>/dev/null)" != "$(kwin_version)" ]]; then
            echo "  the plugin does not fit this KWin: ./glass.sh install"
        fi
        echo "switched on (kwinrc): $(kread Plugins ${EFFECT}Enabled false)"
        echo "KWin's own blur (kwinrc): $(kread Plugins blurEnabled true)"
        if effects isEffectLoaded $EFFECT | grep -q boolean; then
            is_loaded $EFFECT && echo "loaded now: ReBreeze Glass" || true
            is_loaded blur && echo "loaded now: KWin's blur" || true
            is_loaded $EFFECT || is_loaded blur || echo "loaded now: no blur"
        else
            echo "loaded now: unknown (KWin does not answer)"
        fi
        ;;
    uninstall)
        "$0" disable
        plugin=$(installed_plugin)
        # only the files of this effect, only below ~/.local
        case "$plugin" in "$PREFIX"/*/kwin/effects/plugins/$EFFECT.so) rm -f "$plugin" ;; esac
        rm -f "$PREFIX/bin/rebreeze-glass-check" "$STATE/plugin" "$STATE/kwin-version" "$ENVFILE"
        rmdir "$STATE" 2>/dev/null || true
        kwriteconfig6 --file kwinrc --group Plugins --key ${EFFECT}Enabled --delete
        echo "• ReBreeze Glass removed"
        ;;
    test)
        TEST_BUILD=$(rebreeze_test_build_dir glass)
        rebreeze_test_build "$SRC" "$TEST_BUILD"
        "$TEST_BUILD/bin/glass-colortest"
        exec "$SRC/tests/run.sh" "$TEST_BUILD" "${@:2}"
        ;;
    *) sed -n '2,22p' "$0"; exit 1 ;;
esac
