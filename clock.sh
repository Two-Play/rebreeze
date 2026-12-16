#!/usr/bin/env bash
# Build, test and install the ReBreeze clock (apps/clock): alarms, timers,
# a stopwatch, a world clock and focus sessions.
#
#   ./clock.sh run           build in the toolbox and start it from the build folder
#   ./clock.sh install       build, install to ~/.local, and start the background
#                            part (a systemd user unit) that rings alarms and
#                            timers while the window is closed, with every session
#   ./clock.sh uninstall     stop the background part and remove everything again
#   ./clock.sh test [shots]  the unit test and the window test in a throw-away
#                            session on a test clock, dark, light and German
#
# Built in the same toolbox as the settings app (see settings.sh).
set -euo pipefail
cd "$(dirname "$(readlink -f "$0")")"

TOOLBOX="${TOOLBOX:-rebreeze-dev}"
PREFIX="$HOME/.local"
BUILD="${XDG_CACHE_HOME:-$HOME/.cache}/rebreeze/clock-build"
DESKTOP=org.kde.rebreeze.clock.desktop
UNIT=rebreeze-clock.service
UNITDIR="${XDG_CONFIG_HOME:-$HOME/.config}/systemd/user"

build() {
    if ! podman container exists "$TOOLBOX" 2>/dev/null; then
        echo "Toolbox \"$TOOLBOX\" does not exist – see the comment at the top of settings.sh." >&2
        exit 1
    fi
    mkdir -p "$(dirname "$BUILD")"
    toolbox run -c "$TOOLBOX" bash -c "
        cmake -S '$PWD/apps/clock' -B '$BUILD' -G Ninja \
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
        mkdir -p "$UNITDIR"
        sed "s|@BINDIR@|$PREFIX/bin|" apps/clock/systemd/$UNIT >"$UNITDIR/$UNIT"
        systemctl --user daemon-reload
        systemctl --user enable "$UNIT" >/dev/null
        systemctl --user restart "$UNIT"
        echo "• ReBreeze clock installed: $PREFIX/bin/rebreeze-clock"
        echo "  its background part runs now and with every session ($UNIT)"
        ;;
    run)
        build
        exec "$BUILD/rebreeze-clock" "${@:2}"
        ;;
    uninstall)
        systemctl --user disable --now "$UNIT" >/dev/null 2>&1 || true
        rm -f "$UNITDIR/$UNIT"
        systemctl --user daemon-reload 2>/dev/null || true
        rm -f "$PREFIX/bin/rebreeze-clock" \
              "$PREFIX/share/applications/$DESKTOP" \
              "$PREFIX/share/locale/de/LC_MESSAGES/rebreeze-clock.mo"
        update-desktop-database "$PREFIX/share/applications" 2>/dev/null || true
        kbuildsycoca6 >/dev/null 2>&1 || true
        echo "• ReBreeze clock removed (its alarms stay in ~/.config/rebreeze-clockrc)"
        ;;
    test)
        build
        SHOTS="${2:-}"
        status=0
        echo "• logic (unit test)"
        out=$(toolbox run -c "$TOOLBOX" bash -c "cd '$BUILD' && ./clocktest" 2>&1) || status=1
        grep -E "^(FAIL|Totals)|Loc:|Actual|Expected" <<<"$out" || true
        for run in dark light de; do
            echo "• window: $run"
            case $run in
                dark) env=() ;;
                light) env=(REBREEZE_TEST_SCHEME=light) ;;
                de) env=(REBREEZE_TEST_LANGUAGE=de) ;;
            esac
            out=$(env "${env[@]}" ${SHOTS:+REBREEZE_TEST_LOG="$SHOTS/$run.log"} apps/clock/tests/run.sh "$BUILD/rebreeze-clock" ${SHOTS:+"$SHOTS/$run"} 2>&1) || status=1
            grep -E "FAIL|RESULT|WARNING|Error" <<<"$out" || true
        done
        # the tests must never touch the user's document portal
        if [ -d "/run/user/$(id -u)/doc" ] && ! findmnt "/run/user/$(id -u)/doc" >/dev/null 2>&1; then
            echo "WARNING: the document portal is not mounted any more – systemctl --user restart xdg-document-portal.service" >&2
            status=1
        fi
        exit $status
        ;;
    *) sed -n '2,12p' "$0"; exit 1 ;;
esac
