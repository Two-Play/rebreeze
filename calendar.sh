#!/usr/bin/env bash
# Build, test and install the ReBreeze calendar (apps/calendar): events in
# local iCalendar files, in a month, week, day and agenda view.
#
#   ./calendar.sh run           build in the toolbox and start it from the build folder
#   ./calendar.sh install       build, install to ~/.local, and start the background
#                               part (a systemd user unit) that shows reminders
#                               while the window is closed, with every session
#   ./calendar.sh uninstall     stop the background part and remove everything again
#   ./calendar.sh test [shots]  the unit test and the window test in a throw-away
#                               session on a test clock, dark, light and German
#
# Built in the same toolbox as the settings app (see settings.sh).
set -euo pipefail
cd "$(dirname "$(readlink -f "$0")")"

TOOLBOX="${TOOLBOX:-rebreeze-dev}"
PREFIX="$HOME/.local"
. tools/build.sh
BUILD=$(rebreeze_build_dir calendar)
# the tests use a build of their own, with the test switches (tools/build.sh)
TEST_BUILD=$(rebreeze_test_build_dir calendar)
DESKTOP=org.kde.rebreeze.calendar.desktop
UNIT=rebreeze-calendar.service
UNITDIR="${XDG_CONFIG_HOME:-$HOME/.config}/systemd/user"

build() { rebreeze_build apps/calendar "$BUILD"; }
test_build() { rebreeze_test_build apps/calendar "$TEST_BUILD"; }
# installing only copies files into ~/.local: with the host's cmake, or (the
# toolbox shares the home folder) with the toolbox's when the host has none
install_build() { rebreeze_install "$BUILD"; }

case "${1:-}" in
    install)
        build
        install_build
        update-desktop-database "$PREFIX/share/applications" 2>/dev/null || true
        kbuildsycoca6 >/dev/null 2>&1 || true
        mkdir -p "$UNITDIR"
        sed "s|@BINDIR@|$PREFIX/bin|" apps/calendar/systemd/$UNIT >"$UNITDIR/$UNIT"
        systemctl --user daemon-reload
        systemctl --user enable "$UNIT" >/dev/null
        systemctl --user restart "$UNIT"
        echo "• ReBreeze calendar installed: $PREFIX/bin/rebreeze-calendar"
        echo "  its background part runs now and with every session ($UNIT)"
        ;;
    run)
        build
        exec "$BUILD/rebreeze-calendar" "${@:2}"
        ;;
    uninstall)
        systemctl --user disable --now "$UNIT" >/dev/null 2>&1 || true
        rm -f "$UNITDIR/$UNIT"
        systemctl --user daemon-reload 2>/dev/null || true
        rm -f "$PREFIX/bin/rebreeze-calendar" \
              "$PREFIX/share/applications/$DESKTOP" \
              "$PREFIX/share/locale/de/LC_MESSAGES/rebreeze-calendar.mo"
        update-desktop-database "$PREFIX/share/applications" 2>/dev/null || true
        kbuildsycoca6 >/dev/null 2>&1 || true
        echo "• ReBreeze calendar removed (your calendars stay in ~/.local/share/rebreeze-calendar)"
        # the shared library goes with the last app that used it
        rebreeze_uninstalled calendar
        ;;
    test)
        test_build
        SHOTS="${2:-}"
        status=0
        echo "• logic (unit test)"
        out=$(toolbox run -c "$TOOLBOX" bash -c "cd '$TEST_BUILD' && ./calendartest" 2>&1) || status=1
        grep -E "^(FAIL|Totals)|Loc:|Actual|Expected|error" <<<"$out" || true
        for run in dark light de; do
            echo "• window: $run"
            case $run in
                dark) env=() ;;
                light) env=(REBREEZE_TEST_SCHEME=light) ;;
                de) env=(REBREEZE_TEST_LANGUAGE=de) ;;
            esac
            out=$(env "${env[@]}" ${SHOTS:+REBREEZE_TEST_LOG="$SHOTS/$run.log"} apps/calendar/tests/run.sh "$TEST_BUILD/rebreeze-calendar" ${SHOTS:+"$SHOTS/$run"} 2>&1) || status=1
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
