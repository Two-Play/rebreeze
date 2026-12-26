#!/usr/bin/env bash
# Build and install the ReBreeze 3D viewer (apps/modelviewer).
#
#   ./modelviewer.sh install     build in the toolbox, install to ~/.local
#                                (start menu entry, opens 3D files)
#   ./modelviewer.sh run [file]  build and start it from the build folder
#   ./modelviewer.sh uninstall   remove it again
#   ./modelviewer.sh test        build, then run the tests in a throw-away
#                                session (dark, light and German)
#
# Built in the same toolbox as the settings app (see settings.sh). Qt Quick
# 3D is only needed to run it (host package qt6-qtquick3d), not to build it.
set -euo pipefail
cd "$(dirname "$(readlink -f "$0")")"

TOOLBOX="${TOOLBOX:-rebreeze-dev}"
PREFIX="$HOME/.local"
. tools/build.sh
BUILD=$(rebreeze_build_dir modelviewer)
# the tests use a build of their own, with the test switches (tools/build.sh)
TEST_BUILD=$(rebreeze_test_build_dir modelviewer)
DESKTOP=org.kde.rebreeze.modelviewer.desktop
MIME=rebreeze-modelviewer-mime.xml

build() { rebreeze_build apps/modelviewer "$BUILD"; }
test_build() { rebreeze_test_build apps/modelviewer "$TEST_BUILD"; }
# installing only copies files into ~/.local: with the host's cmake, or (the
# toolbox shares the home folder) with the toolbox's when the host has none
install_build() { rebreeze_install "$BUILD"; }
quick3d_check() {
    if [ ! -d /usr/lib64/qt6/qml/QtQuick3D/AssetUtils ] && [ ! -d /usr/lib/qt6/qml/QtQuick3D/AssetUtils ]; then
        echo "Note: Qt Quick 3D is missing on this system (package qt6-qtquick3d); the viewer needs it to show models." >&2
    fi
}

case "${1:-}" in
    install)
        build
        install_build
        update-mime-database "$PREFIX/share/mime" 2>/dev/null || true
        update-desktop-database "$PREFIX/share/applications" 2>/dev/null || true
        kbuildsycoca6 >/dev/null 2>&1 || true
        quick3d_check
        echo "• ReBreeze 3D viewer installed: $PREFIX/bin/rebreeze-modelviewer"
        echo "  To open 3D files with it by default: right-click a model › Open with › 3D Viewer › Always"
        ;;
    run)
        build
        quick3d_check
        exec "$BUILD/rebreeze-modelviewer" "${@:2}"
        ;;
    test)
        test_build
        status=0
        for run in dark light de; do
            echo "== $run"
            case $run in
                de) REBREEZE_TEST_LANGUAGE=de apps/modelviewer/tests/run.sh "$TEST_BUILD/rebreeze-modelviewer" || status=1 ;;
                *) REBREEZE_TEST_SCHEME=$run apps/modelviewer/tests/run.sh "$TEST_BUILD/rebreeze-modelviewer" || status=1 ;;
            esac
        done
        exit $status
        ;;
    uninstall)
        rm -f "$PREFIX/bin/rebreeze-modelviewer" \
              "$PREFIX/share/applications/$DESKTOP" \
              "$PREFIX/share/mime/packages/$MIME" \
              "$PREFIX/share/locale/de/LC_MESSAGES/rebreeze-modelviewer.mo"
        update-mime-database "$PREFIX/share/mime" 2>/dev/null || true
        update-desktop-database "$PREFIX/share/applications" 2>/dev/null || true
        kbuildsycoca6 >/dev/null 2>&1 || true
        echo "• ReBreeze 3D viewer removed"
        # the shared library goes with the last app that used it
        rebreeze_uninstalled modelviewer
        ;;
    *) sed -n '2,9p' "$0"; exit 1 ;;
esac
