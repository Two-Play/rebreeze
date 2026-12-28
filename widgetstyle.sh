#!/usr/bin/env bash
# Build and install the ReBreeze widget style (apps/widgetstyle): dialogs of
# Qt widget apps in the ReBreeze look, everything else unchanged.
#
#   ./widgetstyle.sh build       build in the toolbox
#   ./widgetstyle.sh install     build, install to ~/.local and make it the
#                                widget style (takes effect after signing in again)
#   ./widgetstyle.sh uninstall   remove it and restore the previous style
#   ./widgetstyle.sh test        run apps/widgetstyle/tests/run.sh
#
# Built in the same toolbox as the settings app (see settings.sh).
set -euo pipefail
cd "$(dirname "$(readlink -f "$0")")"

TOOLBOX="${TOOLBOX:-rebreeze-dev}"
PREFIX="$HOME/.local"
CONF="${XDG_CONFIG_HOME:-$HOME/.config}"
. tools/build.sh
BUILD=$(rebreeze_build_dir widgetstyle)
# Qt only looks for plugins in its own folder and in QT_PLUGIN_PATH: the
# session gets the folder in ~/.local through environment.d
ENVFILE="$CONF/environment.d/rebreeze-widgetstyle.conf"

build() { rebreeze_build apps/widgetstyle "$BUILD"; }
# installing only copies files into ~/.local: with the host's cmake, or (the
# toolbox shares the home folder) with the toolbox's when the host has none
install_build() { rebreeze_install "$BUILD"; }
# the plugin folder below ~/.local (lib64/qt6/plugins on Fedora)
plugin_dir() {
    local dir file
    # where the install really put it. The cache does not always say: ECM
    # 6.33 (Fedora 45) leaves KDE_INSTALL_QTPLUGINDIR empty there and
    # installs to lib64/plugins, and the guess below then named a folder
    # that does not exist – Qt never found the style and uninstall left it.
    file=$(grep -m1 '/styles/rebreeze6\.so$' "$BUILD/install_manifest.txt" 2>/dev/null || true)
    if [[ -n "$file" ]]; then
        echo "${file%/styles/rebreeze6.so}"
        return
    fi
    dir=$(sed -n 's/^KDE_INSTALL_QTPLUGINDIR:[A-Z]*=//p' "$BUILD/CMakeCache.txt" 2>/dev/null)
    [[ -z "$dir" ]] && dir=lib64/qt6/plugins
    [[ "$dir" = /* ]] || dir="$PREFIX/$dir"
    echo "$dir"
}

case "${1:-}" in
    build)
        build
        echo "• built: $BUILD/plugins/styles/rebreeze6.so"
        ;;
    install)
        build
        install_build
        PLUGINS=$(plugin_dir)
        mkdir -p "$(dirname "$ENVFILE")"
        printf '# ReBreeze widget style (widgetstyle.sh)\nQT_PLUGIN_PATH=%s${QT_PLUGIN_PATH:+:$QT_PLUGIN_PATH}\n' "$PLUGINS" >"$ENVFILE"
        # remember the style before (the first time only) and draw on top of it
        current=$(kreadconfig6 --file kdeglobals --group KDE --key widgetStyle --default "")
        if [[ "$(kreadconfig6 --file kdeglobals --group ReBreeze --key PreviousWidgetStyleSaved --default false)" != true ]]; then
            kwriteconfig6 --file kdeglobals --group ReBreeze --key PreviousWidgetStyle "$current"
            kwriteconfig6 --file kdeglobals --group ReBreeze --key PreviousWidgetStyleSaved true
            base="$current"
            # ReBreeze needs a real style below it
            [[ -z "$base" || "${base,,}" == rebreeze ]] && base=Breeze
            kwriteconfig6 --file kdeglobals --group ReBreeze --key BaseWidgetStyle "$base"
        fi
        kwriteconfig6 --file kdeglobals --group KDE --key widgetStyle ReBreeze
        echo "• ReBreeze widget style installed: $PLUGINS/styles/rebreeze6.so"
        echo "  on top of $(kreadconfig6 --file kdeglobals --group ReBreeze --key BaseWidgetStyle --default Breeze); apps use it after signing in again"
        ;;
    uninstall)
        if [[ "$(kreadconfig6 --file kdeglobals --group ReBreeze --key PreviousWidgetStyleSaved --default false)" == true ]]; then
            previous=$(kreadconfig6 --file kdeglobals --group ReBreeze --key PreviousWidgetStyle --default "")
            if [[ -n "$previous" ]]; then
                kwriteconfig6 --file kdeglobals --group KDE --key widgetStyle "$previous"
            else
                kwriteconfig6 --file kdeglobals --group KDE --key widgetStyle --delete
            fi
        elif [[ "$(kreadconfig6 --file kdeglobals --group KDE --key widgetStyle --default "")" == ReBreeze ]]; then
            kwriteconfig6 --file kdeglobals --group KDE --key widgetStyle --delete
        fi
        for key in PreviousWidgetStyle PreviousWidgetStyleSaved BaseWidgetStyle; do
            kwriteconfig6 --file kdeglobals --group ReBreeze --key "$key" --delete
        done
        # also where older versions of this script could not find it
        rm -f "$(plugin_dir)/styles/rebreeze6.so" "$PREFIX/lib64/plugins/styles/rebreeze6.so" \
              "$PREFIX/lib/plugins/styles/rebreeze6.so" "$ENVFILE"
        echo "• ReBreeze widget style removed (style: $(kreadconfig6 --file kdeglobals --group KDE --key widgetStyle --default Breeze))"
        ;;
    test)
        build
        exec apps/widgetstyle/tests/run.sh "$BUILD" "${@:2}"
        ;;
    *) sed -n '2,10p' "$0"; exit 1 ;;
esac
