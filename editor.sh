#!/usr/bin/env bash
# Build and install the ReBreeze text editor (apps/editor).
#
#   ./editor.sh install     build in the toolbox, install to ~/.local
#   ./editor.sh run         build and start it from the build folder
#   ./editor.sh uninstall   remove it again
#   ./editor.sh test        build and run its tests in a throw-away session
#
# Built in the same toolbox as the settings app (see settings.sh).
set -euo pipefail
cd "$(dirname "$(readlink -f "$0")")"

TOOLBOX="${TOOLBOX:-rebreeze-dev}"
PREFIX="$HOME/.local"
. tools/build.sh
BUILD=$(rebreeze_build_dir editor)
# the tests use a build of their own, with the test switches (tools/build.sh)
TEST_BUILD=$(rebreeze_test_build_dir editor)
DESKTOP=org.kde.rebreeze.editor.desktop

build() { rebreeze_build apps/editor "$BUILD"; }
test_build() { rebreeze_test_build apps/editor "$TEST_BUILD"; }

case "${1:-}" in
    install)
        build
        rebreeze_install "$BUILD"
        update-desktop-database "$PREFIX/share/applications" 2>/dev/null || true
        kbuildsycoca6 >/dev/null 2>&1 || true
        echo "• ReBreeze editor installed: $PREFIX/bin/rebreeze-editor"
        ;;
    run)
        build
        exec "$BUILD/rebreeze-editor" "${@:2}"
        ;;
    test)
        test_build
        status=0
        apps/editor/tests/run.sh "$TEST_BUILD/rebreeze-editor" "${@:2}" || status=1
        # the tests must never touch the user's document portal
        if [ -d "/run/user/$(id -u)/doc" ] && ! findmnt "/run/user/$(id -u)/doc" >/dev/null 2>&1; then
            echo "WARNING: the document portal is not mounted any more – systemctl --user restart xdg-document-portal.service" >&2
            status=1
        fi
        exit $status
        ;;
    uninstall)
        rm -f "$PREFIX/bin/rebreeze-editor" \
              "$PREFIX/share/applications/$DESKTOP" \
              "$PREFIX/share/locale/de/LC_MESSAGES/rebreeze-editor.mo"
        update-desktop-database "$PREFIX/share/applications" 2>/dev/null || true
        echo "• ReBreeze editor removed"
        # the shared library goes with the last app that used it
        rebreeze_uninstalled editor
        ;;
    *) sed -n '2,7p' "$0"; exit 1 ;;
esac
