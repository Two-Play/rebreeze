#!/usr/bin/env bash
# Build, test and install the ReBreeze calculator (apps/calculator).
#
#   ./calculator.sh run           build in the toolbox and start it from the build folder
#   ./calculator.sh install       build in the toolbox, install to ~/.local
#   ./calculator.sh uninstall     remove it again
#   ./calculator.sh test [shots]  the engine's unit test and the window test in
#                                 a throw-away session, dark, light and German
#
# Built in the same toolbox as the settings app (see settings.sh).
set -euo pipefail
cd "$(dirname "$(readlink -f "$0")")"

TOOLBOX="${TOOLBOX:-rebreeze-dev}"
PREFIX="$HOME/.local"
BUILD="${XDG_CACHE_HOME:-$HOME/.cache}/rebreeze/calculator-build"
DESKTOP=org.kde.rebreeze.calculator.desktop

build() {
    if ! podman container exists "$TOOLBOX" 2>/dev/null; then
        echo "Toolbox \"$TOOLBOX\" does not exist – see the comment at the top of settings.sh." >&2
        exit 1
    fi
    mkdir -p "$(dirname "$BUILD")"
    toolbox run -c "$TOOLBOX" bash -c "
        cmake -S '$PWD/apps/calculator' -B '$BUILD' -G Ninja \
              -DCMAKE_BUILD_TYPE=RelWithDebInfo -DCMAKE_INSTALL_PREFIX='$PREFIX' >'$BUILD.log' 2>&1 &&
        cmake --build '$BUILD'"
}
# installing only copies files into ~/.local: with the host's cmake, or (the
# toolbox shares the home folder) with the toolbox's when the host has none
install_build() {
    if command -v cmake >/dev/null; then
        cmake --install "$BUILD" >/dev/null
    else
        toolbox run -c "$TOOLBOX" cmake --install "$BUILD" >/dev/null
    fi
}

case "${1:-}" in
    install)
        build
        install_build
        update-desktop-database "$PREFIX/share/applications" 2>/dev/null || true
        kbuildsycoca6 >/dev/null 2>&1 || true
        echo "• ReBreeze calculator installed: $PREFIX/bin/rebreeze-calculator"
        ;;
    run)
        build
        exec "$BUILD/rebreeze-calculator" "${@:2}"
        ;;
    uninstall)
        rm -f "$PREFIX/bin/rebreeze-calculator" \
              "$PREFIX/share/applications/$DESKTOP" \
              "$PREFIX/share/locale/de/LC_MESSAGES/rebreeze-calculator.mo"
        update-desktop-database "$PREFIX/share/applications" 2>/dev/null || true
        kbuildsycoca6 >/dev/null 2>&1 || true
        echo "• ReBreeze calculator removed"
        ;;
    test)
        build
        SHOTS="${2:-}"
        status=0
        echo "• engine"
        toolbox run -c "$TOOLBOX" bash -c "cd '$BUILD' && QT_QPA_PLATFORM=offscreen LANGUAGE=en ./enginetest" | tail -2 || status=1
        for run in dark light de; do
            echo "• window: $run"
            case $run in
                dark) env=() ;;
                light) env=(REBREEZE_TEST_SCHEME=light) ;;
                de) env=(REBREEZE_TEST_LANGUAGE=de) ;;
            esac
            out=$(env "${env[@]}" apps/calculator/tests/run.sh "$BUILD/rebreeze-calculator" ${SHOTS:+"$SHOTS/$run"} 2>&1) || status=1
            grep -E "FAIL|RESULT|WARNING|Error" <<<"$out" || true
        done
        # the tests must never touch the user's document portal
        if [ -d "/run/user/$(id -u)/doc" ] && ! findmnt "/run/user/$(id -u)/doc" >/dev/null 2>&1; then
            echo "WARNING: the document portal is not mounted any more – systemctl --user restart xdg-document-portal.service" >&2
            status=1
        fi
        exit $status
        ;;
    *) sed -n '2,8p' "$0"; exit 1 ;;
esac
