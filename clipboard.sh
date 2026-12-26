#!/usr/bin/env bash
# Build, test and install ReBreeze Clipboard (apps/clipboard): the clipboard
# history (Meta+V) and the emoji picker (Meta+.), two small popups at the
# pointer. The history is Klipper's own; a widget without a face
# (plasmoid/org.kde.rebreeze.clipboard) hands it over from inside Plasma.
#
#   ./clipboard.sh run [--emoji]   build and show a popup now, from the build folder
#                                  (no shortcut, no widget: text entries only)
#   ./clipboard.sh install         build and install to ~/.local; changes nothing else
#   ./clipboard.sh enable          give Meta+V and Meta+. to the popups (the former
#                                  owners are remembered) and add the widget to the
#                                  system tray, invisible
#   ./clipboard.sh disable         give both shortcuts back and take the widget out
#   ./clipboard.sh paste on|off    let the popups paste the chosen entry into the
#                                  window that had the focus by pressing Shift+Insert
#                                  for you (off, the default: they only copy)
#   ./clipboard.sh status          who has the shortcuts, and whether pasting is on
#   ./clipboard.sh uninstall       disable, and remove the program again
#   ./clipboard.sh test [shots]    its tests in a throw-away session with test entries
#
# Built in the same toolbox as the settings app (see settings.sh).
set -euo pipefail
cd "$(dirname "$(readlink -f "$0")")"

TOOLBOX="${TOOLBOX:-rebreeze-dev}"
PREFIX="$HOME/.local"
. tools/build.sh
BUILD=$(rebreeze_build_dir clipboard)
# the tests use a build of their own, with the test switches (tools/build.sh)
TEST_BUILD=$(rebreeze_test_build_dir clipboard)
DATA="${XDG_DATA_HOME:-$HOME/.local/share}"
DESKTOP="$DATA/applications/org.kde.rebreeze.clipboard.desktop"
PROGRAM="$PREFIX/bin/rebreeze-clipboard"
WIDGET=org.kde.rebreeze.clipboard
# the line a compositor asks for before it hands out its fake-input protocol
# (written with "paste on"; the switch itself is the program's, --paste)
ALLOW="X-KDE-Wayland-Interfaces=org_kde_kwin_fake_input"
DENY="X-ReBreeze-Paste=off"

build() { rebreeze_build apps/clipboard "$BUILD"; }
test_build() { rebreeze_test_build apps/clipboard "$TEST_BUILD"; }

# The desktop file: what the shortcuts start. $1: the paste line; $2 = keys:
# with the two shortcuts, which is what makes KGlobalAccel know the program
# (written by "enable" only: installing alone claims no key).
write_desktop() {
    local keys=(-e '/^@KEY_/d')
    [ "${2:-}" = keys ] && keys=(-e 's|^@KEY_HISTORY@|X-KDE-Shortcuts=Meta+V|' -e 's|^@KEY_EMOJI@|X-KDE-Shortcuts=Meta+.|')
    mkdir -p "$(dirname "$DESKTOP")"
    sed -e "s|@EXEC@|$PROGRAM|g" -e "s|@PASTE@|$1|" "${keys[@]}" apps/clipboard/org.kde.rebreeze.clipboard.desktop.in >"$DESKTOP.new"
    mv "$DESKTOP.new" "$DESKTOP"
    update-desktop-database "$DATA/applications" 2>/dev/null || true
    kbuildsycoca6 >/dev/null 2>&1 || true
}
paste_line() {
    if grep -qxF "$ALLOW" "$DESKTOP" 2>/dev/null; then echo "$ALLOW"; else echo "$DENY"; fi
}
# "keys" when the installed desktop file has the shortcuts (enabled)
keys_state() {
    if grep -q "^X-KDE-Shortcuts=" "$DESKTOP" 2>/dev/null; then echo keys; else echo nokeys; fi
}
need_installed() {
    if [ ! -x "$PROGRAM" ] || [ ! -f "$DESKTOP" ]; then
        echo "ReBreeze Clipboard is not installed – run ./clipboard.sh install first." >&2
        exit 1
    fi
}
# the program that runs in the background ends; the next shortcut starts it anew
quit_running() { [ -x "$PROGRAM" ] && "$PROGRAM" --quit >/dev/null 2>&1 || true; }

# The widget in every system tray: on ($1 = true) or out again. It never
# shows (its status is "hidden"); a tray without a list of its own loads
# every tray widget that is installed, there nothing has to be written.
tray_widget() {
    dbus-send --session --print-reply --type=method_call --dest=org.kde.plasmashell /PlasmaShell \
        org.kde.PlasmaShell.evaluateScript "string:panels().forEach(function (p) {
          p.widgets('org.kde.plasma.systemtray').forEach(function (t) {
            t.currentConfigGroup = ['General'];
            function list(key) { var v = t.readConfig(key, []); return (typeof v === 'string' ? v.split(',') : v).filter(function (x) { return x; }); }
            var mine = '$WIDGET';
            var extra = list('extraItems');
            if (extra.length) {
              extra = extra.filter(function (x) { return x !== mine; });
              if ($1) extra.push(mine);
              t.writeConfig('extraItems', extra);
            }
            if (!$1) {
              t.writeConfig('shownItems', list('shownItems').filter(function (x) { return x !== mine; }));
              t.writeConfig('hiddenItems', list('hiddenItems').filter(function (x) { return x !== mine; }));
            }
            t.reloadConfig();
          });
        });" >/dev/null 2>&1 || true
}

case "${1:-}" in
    run)
        build
        exec "$BUILD/rebreeze-clipboard" "${2:---history}"
        ;;
    install)
        build
        quit_running
        keep=$(paste_line); keys=$(keys_state)
        rebreeze_install "$BUILD"
        write_desktop "$keep" "$keys"
        echo "• ReBreeze Clipboard installed: $PROGRAM"
        echo "  ./clipboard.sh enable gives it Meta+V and Meta+.; nothing else was changed."
        ;;
    enable)
        need_installed
        kpackagetool6 --type Plasma/Applet --upgrade "plasmoid/$WIDGET" >/dev/null 2>&1 \
            || kpackagetool6 --type Plasma/Applet --install "plasmoid/$WIDGET" >/dev/null
        tray_widget true
        echo "• The clipboard widget is in the system tray (it shows nothing): pictures, pinning and deleting work"
        write_desktop "$(paste_line)" keys
        # KGlobalAccel reads the new desktop file
        sleep 1
        "$PROGRAM" --shortcuts enable
        if "$PROGRAM" --paste status | grep -q "pasting: on"; then
            echo "  Choosing an entry pastes it into the window that had the focus (./clipboard.sh paste off: only copy)."
        else
            echo "  Choosing an entry copies it; paste it with Ctrl+V (./clipboard.sh paste on: paste at once)."
        fi
        ;;
    disable)
        if [ -x "$PROGRAM" ]; then "$PROGRAM" --shortcuts disable || true; fi
        quit_running
        [ -f "$DESKTOP" ] && write_desktop "$(paste_line)" nokeys
        tray_widget false
        kpackagetool6 --type Plasma/Applet --remove "$WIDGET" >/dev/null 2>&1 || true
        echo "• ReBreeze Clipboard is off: the shortcuts are back where they were, the widget is out of the tray"
        ;;
    paste)
        need_installed
        case "${2:-}" in
            on)
                # the program's own switch, and the line KWin is meant to ask for
                "$PROGRAM" --paste on >/dev/null
                write_desktop "$ALLOW" "$(keys_state)"
                quit_running
                echo "• Pasting is on: after you choose an entry, $PROGRAM presses Shift+Insert for the window that had the focus."
                echo "  ./clipboard.sh paste off turns it off again."
                ;;
            off)
                "$PROGRAM" --paste off >/dev/null
                write_desktop "$DENY" "$(keys_state)"
                quit_running
                echo "• Pasting is off: the popups copy the chosen entry, you paste it with Ctrl+V."
                ;;
            *) echo "./clipboard.sh paste on|off" >&2; exit 1 ;;
        esac
        ;;
    status)
        need_installed
        "$PROGRAM" --shortcuts status || true
        "$PROGRAM" --paste status
        ;;
    uninstall)
        if [ -x "$PROGRAM" ]; then "$PROGRAM" --shortcuts disable || true; fi
        quit_running
        tray_widget false
        kpackagetool6 --type Plasma/Applet --remove "$WIDGET" >/dev/null 2>&1 || true
        rm -f "$PROGRAM" "$DESKTOP" "$PREFIX/share/locale/de/LC_MESSAGES/rebreeze-clipboard.mo"
        update-desktop-database "$DATA/applications" 2>/dev/null || true
        kbuildsycoca6 >/dev/null 2>&1 || true
        echo "• ReBreeze Clipboard removed (Klipper's history is untouched)"
        # the shared library goes with the last app that used it
        rebreeze_uninstalled clipboard
        ;;
    test)
        test_build
        SHOTS="${2:-}"
        status=0
        # with the bridge and the paste keys; with the bridge, only copying,
        # light; German, without the bridge (a stand-in for Klipper's D-Bus interface)
        for run in paste copy textonly; do
            echo "• popups: $run"
            case $run in
                paste) env=() ;;
                copy) env=(REBREEZE_TEST_NOPASTE=1 REBREEZE_TEST_SCHEME=light) ;;
                textonly) env=(REBREEZE_TEST_KLIPPER=fake REBREEZE_TEST_LANGUAGE=de) ;;
            esac
            out=$(env "${env[@]}" ${SHOTS:+REBREEZE_TEST_LOG="$SHOTS/$run.log"} apps/clipboard/tests/run.sh "$TEST_BUILD/rebreeze-clipboard" ${SHOTS:+"$SHOTS/$run"} 2>&1) || status=1
            grep -E "FAIL|RESULT|NOTE|WARNING|Error" <<<"$out" || true
        done
        echo "• shortcuts (KGlobalAccel of a nested KWin)"
        out=$(apps/clipboard/tests/shortcuts.sh "$TEST_BUILD/rebreeze-clipboard" 2>&1) || status=1
        grep -E "FAIL|RESULT|WARNING" <<<"$out" || true
        # the tests must never touch the user's document portal
        if [ -d "/run/user/$(id -u)/doc" ] && ! findmnt -t fuse.portal "/run/user/$(id -u)/doc" >/dev/null 2>&1; then
            echo "WARNING: the document portal is not mounted any more – systemctl --user restart xdg-document-portal.service" >&2
            status=1
        fi
        exit $status
        ;;
    *) sed -n '2,20p' "$0" | sed 's/^# \{0,1\}//'; exit 1 ;;
esac
