#!/usr/bin/env bash
# Build, test and install ReBreeze Notes (apps/notes): sticky notes on the
# desktop, kept as Markdown files in ~/.local/share/rebreeze-notes.
#
#   ./notes.sh run           build in the toolbox and start it from the build folder
#   ./notes.sh install       build, install to ~/.local, and start the background
#                            part (a systemd user unit) that puts the notes back
#                            on the desktop with every session
#   ./notes.sh uninstall     stop the background part and remove the program
#                            again (the notes themselves stay)
#   ./notes.sh test [shots]  the unit test and the window test in a throw-away
#                            session with test notes, dark, light and German
#
# Built in the same toolbox as the settings app (see settings.sh).
set -euo pipefail
cd "$(dirname "$(readlink -f "$0")")"

TOOLBOX="${TOOLBOX:-rebreeze-dev}"
PREFIX="$HOME/.local"
. tools/build.sh
BUILD=$(rebreeze_build_dir notes)
DESKTOP=org.kde.rebreeze.notes.desktop
UNIT=rebreeze-notes.service
UNITDIR="${XDG_CONFIG_HOME:-$HOME/.config}/systemd/user"

build() { rebreeze_build apps/notes "$BUILD"; }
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
        sed "s|@BINDIR@|$PREFIX/bin|" apps/notes/systemd/$UNIT >"$UNITDIR/$UNIT"
        systemctl --user daemon-reload
        systemctl --user enable "$UNIT" >/dev/null
        systemctl --user restart "$UNIT"
        echo "• ReBreeze notes installed: $PREFIX/bin/rebreeze-notes"
        echo "  the notes come back on the desktop with every session ($UNIT)"
        ;;
    run)
        build
        exec "$BUILD/rebreeze-notes" "${@:2}"
        ;;
    uninstall)
        systemctl --user disable --now "$UNIT" >/dev/null 2>&1 || true
        rm -f "$UNITDIR/$UNIT"
        systemctl --user daemon-reload 2>/dev/null || true
        rm -f "$PREFIX/bin/rebreeze-notes" \
              "$PREFIX/share/applications/$DESKTOP" \
              "$PREFIX/share/locale/de/LC_MESSAGES/rebreeze-notes.mo" \
              "${XDG_DATA_HOME:-$HOME/.local/share}/kglobalaccel/$DESKTOP"
        update-desktop-database "$PREFIX/share/applications" 2>/dev/null || true
        kbuildsycoca6 >/dev/null 2>&1 || true
        echo "• ReBreeze notes removed (the notes stay in ${XDG_DATA_HOME:-$HOME/.local/share}/rebreeze-notes)"
        ;;
    test)
        build
        SHOTS="${2:-}"
        status=0
        echo "• logic (unit test)"
        # in a temporary home: never the user's notes
        out=$(toolbox run -c "$TOOLBOX" bash -c "cd '$BUILD' && T=\$(mktemp -d) && HOME=\$T XDG_DATA_HOME=\$T/data XDG_CONFIG_HOME=\$T/config QT_QPA_PLATFORM=offscreen QT_FORCE_STDERR_LOGGING=1 LANGUAGE=en ./notestest; s=\$?; rm -rf --one-file-system \"\$T\"; exit \$s" 2>&1) || status=1
        grep -E "^(FAIL|Totals)|Loc:|Actual|Expected" <<<"$out" || true
        for run in dark light de; do
            echo "• windows: $run"
            case $run in
                dark) env=() ;;
                light) env=(REBREEZE_TEST_SCHEME=light) ;;
                de) env=(REBREEZE_TEST_LANGUAGE=de) ;;
            esac
            out=$(env "${env[@]}" ${SHOTS:+REBREEZE_TEST_LOG="$SHOTS/$run.log"} apps/notes/tests/run.sh "$BUILD/rebreeze-notes" ${SHOTS:+"$SHOTS/$run"} 2>&1) || status=1
            grep -E "FAIL|RESULT|WARNING|Error" <<<"$out" || true
        done
        # the tests must never touch the user's document portal
        if [ -d "/run/user/$(id -u)/doc" ] && ! findmnt "/run/user/$(id -u)/doc" >/dev/null 2>&1; then
            echo "WARNING: the document portal is not mounted any more – systemctl --user restart xdg-document-portal.service" >&2
            status=1
        fi
        exit $status
        ;;
    *) sed -n '2,13p' "$0"; exit 1 ;;
esac
