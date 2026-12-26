#!/usr/bin/env bash
# Build, test and install ReBreeze Backup (apps/backup): backs up the home
# folder to a drive, a folder or a share with restic (rsync when restic is
# not installed), restores files from the backups, and shows the system's
# Btrfs snapshots.
#
#   ./backup.sh run           build in the toolbox and start it from the build folder
#   ./backup.sh install       build, install to ~/.local, and set up the background
#                             part: a systemd user timer that backs up on schedule,
#                             and a service that backs up when the drive is plugged in
#   ./backup.sh uninstall     stop the background part and remove everything again
#                             (the backups and ~/.config/rebreeze-backuprc stay)
#   ./backup.sh test [shots]  the unit test (the full backup cycle) and the window
#                             test in a throw-away session, dark, light and German
#                             (restic parts need REBREEZE_BACKUP_RESTIC=<restic> when
#                             restic is not installed; nothing gets installed)
#
# Built in the same toolbox as the settings app (see settings.sh). restic
# is not installed by this script: get it from the Store (or the
# distribution), or the app uses rsync.
set -euo pipefail
cd "$(dirname "$(readlink -f "$0")")"

TOOLBOX="${TOOLBOX:-rebreeze-dev}"
PREFIX="$HOME/.local"
. tools/build.sh
BUILD=$(rebreeze_build_dir backup)
# the tests use a build of their own, with the test switches (tools/build.sh)
TEST_BUILD=$(rebreeze_test_build_dir backup)
DESKTOP=org.kde.rebreeze.backup.desktop
UNITS=(rebreeze-backup.service rebreeze-backup.timer rebreeze-backup-watch.service)
UNITDIR="${XDG_CONFIG_HOME:-$HOME/.config}/systemd/user"

build() { rebreeze_build apps/backup "$BUILD"; }
test_build() { rebreeze_test_build apps/backup "$TEST_BUILD"; }
# installing only copies files into ~/.local (tools/build.sh); never a test build
install_build() { rebreeze_install "$BUILD"; }

case "${1:-}" in
    install)
        build
        install_build
        update-desktop-database "$PREFIX/share/applications" 2>/dev/null || true
        kbuildsycoca6 >/dev/null 2>&1 || true
        mkdir -p "$UNITDIR"
        for u in "${UNITS[@]}"; do
            sed "s|@BINDIR@|$PREFIX/bin|" "apps/backup/systemd/$u" >"$UNITDIR/$u"
        done
        systemctl --user daemon-reload
        systemctl --user enable --now rebreeze-backup.timer >/dev/null
        systemctl --user enable rebreeze-backup-watch.service >/dev/null
        systemctl --user restart rebreeze-backup-watch.service
        echo "• ReBreeze Backup installed: $PREFIX/bin/rebreeze-backup"
        echo "  the timer checks every 15 minutes whether a backup is due (rebreeze-backup.timer)"
        command -v restic >/dev/null || echo "  restic is not installed: backups use rsync (no encryption) – restic comes from the Store"
        ;;
    run)
        build
        exec "$BUILD/rebreeze-backup" "${@:2}"
        ;;
    uninstall)
        systemctl --user disable --now rebreeze-backup.timer rebreeze-backup-watch.service >/dev/null 2>&1 || true
        for u in "${UNITS[@]}"; do rm -f "$UNITDIR/$u"; done
        systemctl --user daemon-reload 2>/dev/null || true
        rm -f "$PREFIX/bin/rebreeze-backup" \
              "$PREFIX/share/applications/$DESKTOP" \
              "$PREFIX/share/locale/de/LC_MESSAGES/rebreeze-backup.mo"
        update-desktop-database "$PREFIX/share/applications" 2>/dev/null || true
        kbuildsycoca6 >/dev/null 2>&1 || true
        echo "• ReBreeze Backup removed (the backups and ~/.config/rebreeze-backuprc stay)"
        # the shared library goes with the last app that used it
        rebreeze_uninstalled backup
        ;;
    test)
        test_build
        SHOTS="${2:-}"
        status=0
        echo "• backup cycle (unit test)"
        apps/backup/tests/run.sh unit "$TEST_BUILD" || status=1
        for run in dark light de; do
            echo "• window: $run"
            case $run in
                dark) env=() ;;
                light) env=(REBREEZE_TEST_SCHEME=light) ;;
                de) env=(REBREEZE_TEST_LANGUAGE=de) ;;
            esac
            out=$(env "${env[@]}" ${SHOTS:+REBREEZE_TEST_LOG="$SHOTS/$run.log"} apps/backup/tests/run.sh window "$TEST_BUILD" ${SHOTS:+"$SHOTS/$run"} 2>&1) || status=1
            grep -E "FAIL|RESULT|WARNING|Error" <<<"$out" || true
        done
        if [ -d "/run/user/$(id -u)/doc" ] && ! findmnt "/run/user/$(id -u)/doc" >/dev/null 2>&1; then
            echo "WARNING: the document portal is not mounted any more – systemctl --user restart xdg-document-portal.service" >&2
            status=1
        fi
        exit $status
        ;;
    *) sed -n '2,15p' "$0"; exit 1 ;;
esac
