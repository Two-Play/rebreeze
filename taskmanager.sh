#!/usr/bin/env bash
# Build and install the ReBreeze task manager (apps/taskmanager).
#
#   ./taskmanager.sh install     build in the toolbox, install to ~/.local,
#                                Ctrl+Shift+Esc, the RAM warning and the
#                                warning about apps that do not start on
#   ./taskmanager.sh run         build and start it from the build folder
#   ./taskmanager.sh uninstall   remove it again
#
# Built in the same toolbox as the settings app (see settings.sh).
set -euo pipefail
cd "$(dirname "$(readlink -f "$0")")"

TOOLBOX="${TOOLBOX:-rebreeze-dev}"
PREFIX="$HOME/.local"
CONF="${XDG_CONFIG_HOME:-$HOME/.config}"
BUILD="${XDG_CACHE_HOME:-$HOME/.cache}/rebreeze/taskmanager-build"
DESKTOP=org.kde.rebreeze.taskmanager.desktop

build() {
    if ! podman container exists "$TOOLBOX" 2>/dev/null; then
        echo "Toolbox \"$TOOLBOX\" does not exist – see the comment at the top of settings.sh." >&2
        exit 1
    fi
    toolbox run -c "$TOOLBOX" bash -c "
        cmake -S '$PWD/apps/taskmanager' -B '$BUILD' -G Ninja \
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
        mkdir -p "$CONF/autostart"
        # with the full path (~/.local/bin is often not in the session's PATH)
        sed "s|^Exec=rebreeze-|Exec=$PREFIX/bin/rebreeze-|" apps/taskmanager/org.kde.rebreeze.taskmanager.watcher.desktop \
            >"$CONF/autostart/org.kde.rebreeze.taskmanager.watcher.desktop"
        update-desktop-database "$PREFIX/share/applications" 2>/dev/null || true
        kbuildsycoca6 >/dev/null 2>&1 || true
        # Ctrl+Shift+Esc right away (kglobalaccel only reads its folder at login)
        gdbus call --session --dest org.kde.kglobalaccel --object-path /kglobalaccel \
            --method org.kde.KGlobalAccel.doRegister "['$DESKTOP', '_launch', 'Task Manager', 'Launch']" >/dev/null 2>&1 || true
        # Ctrl (0x04000000) + Shift (0x02000000) + Esc (0x01000000)
        gdbus call --session --dest org.kde.kglobalaccel --object-path /kglobalaccel \
            --method org.kde.KGlobalAccel.setForeignShortcut "['$DESKTOP', '_launch', '', '']" "[117440512]" >/dev/null 2>&1 || true
        kwriteconfig6 --file rebreeze-taskmanagerrc --group General --key ShortcutRegistered true
        # the watcher (memory warning, apps that could not be started), now
        # and with the new program (later it starts with the session)
        pkill -u "$(id -u)" -f '^(\S*/)?rebreeze-taskmanager --watch' 2>/dev/null || true
        if [[ "$(kreadconfig6 --file rebreeze-taskmanagerrc --group General --key WarnEnabled --default true)" == true ||
              "$(kreadconfig6 --file rebreeze-taskmanagerrc --group General --key LaunchWatchEnabled --default true)" == true ]]; then
            (setsid "$PREFIX/bin/rebreeze-taskmanager" --watch >/dev/null 2>&1 &)
        fi
        echo "• ReBreeze task manager installed: $PREFIX/bin/rebreeze-taskmanager (Ctrl+Shift+Esc)"
        ;;
    run)
        build
        exec "$BUILD/rebreeze-taskmanager" "${@:2}"
        ;;
    uninstall)
        pkill -u "$(id -u)" -f '^(\S*/)?rebreeze-taskmanager --watch' 2>/dev/null || true
        gdbus call --session --dest org.kde.kglobalaccel --object-path /kglobalaccel \
            --method org.kde.KGlobalAccel.unregister "$DESKTOP" "_launch" >/dev/null 2>&1 || true
        rm -f "$PREFIX/bin/rebreeze-taskmanager" \
              "$PREFIX/share/applications/$DESKTOP" \
              "$PREFIX/share/kglobalaccel/$DESKTOP" \
              "$CONF/autostart/org.kde.rebreeze.taskmanager.watcher.desktop" \
              "$PREFIX/share/locale/de/LC_MESSAGES/rebreeze-taskmanager.mo"
        kwriteconfig6 --file rebreeze-taskmanagerrc --group General --key ShortcutRegistered --delete
        echo "• ReBreeze task manager removed"
        ;;
    *) sed -n '2,8p' "$0"; exit 1 ;;
esac
