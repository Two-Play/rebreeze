#!/usr/bin/env bash
# Build and start the ReBreeze UI Gallery (apps/gallery): every building
# block of ReBreeze.Ui and ReBreeze.Style, live and with its code.
#
#   ./gallery.sh run         build in the toolbox and start it from the build folder
#   ./gallery.sh install     build, install to ~/.local (start menu: "UI Gallery")
#   ./gallery.sh uninstall   remove it again
#   ./gallery.sh test        run its tests in a throw-away session
#
# Built in the same toolbox as the settings app (see settings.sh).
set -euo pipefail
cd "$(dirname "$(readlink -f "$0")")"

TOOLBOX="${TOOLBOX:-rebreeze-dev}"
PREFIX="$HOME/.local"
. tools/build.sh
BUILD=$(rebreeze_build_dir gallery)
# the tests use a build of their own, with the test switches (tools/build.sh)
TEST_BUILD=$(rebreeze_test_build_dir gallery)
DESKTOP=org.kde.rebreeze.gallery.desktop

build() { rebreeze_build apps/gallery "$BUILD"; }
test_build() { rebreeze_test_build apps/gallery "$TEST_BUILD"; }

case "${1:-}" in
    run)
        build
        exec "$BUILD/rebreeze-gallery" "${@:2}"
        ;;
    install)
        build
        rebreeze_install "$BUILD"
        update-desktop-database "$PREFIX/share/applications" 2>/dev/null || true
        kbuildsycoca6 >/dev/null 2>&1 || true
        echo "• ReBreeze UI Gallery installed: $PREFIX/bin/rebreeze-gallery"
        ;;
    uninstall)
        rm -f "$PREFIX/bin/rebreeze-gallery" "$PREFIX/share/applications/$DESKTOP" \
              "$PREFIX/share/locale/de/LC_MESSAGES/rebreeze-gallery.mo"
        kbuildsycoca6 >/dev/null 2>&1 || true
        echo "• ReBreeze UI Gallery removed"
        # the shared library goes with the last app that used it
        rebreeze_uninstalled gallery
        ;;
    test)
        test_build
        exec apps/gallery/tests/run.sh "$TEST_BUILD/rebreeze-gallery" "${@:2}"
        ;;
    *)
        sed -n '2,10p' "$0" | sed 's/^# \{0,1\}//'
        exit 1
        ;;
esac
