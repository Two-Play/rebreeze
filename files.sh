#!/usr/bin/env bash
# Build and install the ReBreeze file manager (apps/files).
#
#   ./files.sh install     build in the toolbox and install to ~/.local
#   ./files.sh run         build, install and start it
#   ./files.sh uninstall   remove it again
#   ./files.sh picker on|off|status
#                          use its file picker for "Open file…"/"Save as…"
#                          of apps that ask the desktop portal (Firefox,
#                          Chromium, Flatpak apps …), or KDE's again
#
# Built in a toolbox (default: rebreeze-dev, change with TOOLBOX=name) that
# has the same Fedora release and package versions as this system; the
# result runs directly on the host. Setting up the toolbox once:
#   toolbox create -i registry.fedoraproject.org/fedora-toolbox:<release> rebreeze-dev
#   toolbox run -c rebreeze-dev sudo dnf -y upgrade
#   toolbox run -c rebreeze-dev sudo dnf -y install cmake ninja-build gcc-c++ \
#       extra-cmake-modules gettext qt6-qtbase-devel qt6-qtdeclarative-devel \
#       kf6-kconfig-devel kf6-kcoreaddons-devel kf6-ki18n-devel kf6-kio-devel \
#       kf6-solid-devel kf6-kservice-devel kf6-kfilemetadata-devel
set -euo pipefail
SELF="$(readlink -f "$0")"
cd "$(dirname "$SELF")"

TOOLBOX="${TOOLBOX:-rebreeze-dev}"
PREFIX="$HOME/.local"
. tools/build.sh
BUILD=$(rebreeze_build_dir files)

# ---- the file picker ------------------------------------------------------------
# xdg-desktop-portal picks the backend of each portal from
# <desktop>-portals.conf; one in ~/.config/xdg-desktop-portal replaces the
# system's (/usr/share/xdg-desktop-portal/kde-portals.conf) as a whole, so
# "on" writes a copy of it with one line more – FileChooser goes to
# rebreeze, everything else stays as it was. "off" takes the line out again
# (and the file, if "on" made it).
PORTAL_NAME=rebreeze
# kde after it: should the picker be gone, KDE's dialog comes back by itself
PORTAL_LINE="org.freedesktop.impl.portal.FileChooser=$PORTAL_NAME;kde"
PORTAL_MARK="# rebreeze-files picker (./files.sh picker off removes this)"
PORTAL_MADE="# made by ./files.sh picker on (removed by ./files.sh picker off)"
PORTAL_OFF="#rebreeze-files-was: "
portal_desktop() {
    # the first desktop name, lower case (KDE → kde)
    local d="${XDG_CURRENT_DESKTOP:-KDE}"
    d="${d%%:*}"
    echo "${d,,}"
}
portal_conf() { echo "${XDG_CONFIG_HOME:-$HOME/.config}/xdg-desktop-portal/$(portal_desktop)-portals.conf"; }
portal_restart() {
    # tests set REBREEZE_PICKER_NO_RESTART: never touch the real session
    [ -n "${REBREEZE_PICKER_NO_RESTART:-}" ] && return 0
    # the session bus learns of the new picker service (else only at next login)
    busctl --user call org.freedesktop.DBus /org/freedesktop/DBus org.freedesktop.DBus ReloadConfig >/dev/null 2>&1 || true
    # the portal reads its settings once; apps already running reconnect
    systemctl --user try-restart xdg-desktop-portal.service 2>/dev/null || true
}
# the system's portal settings for this desktop (empty: none)
portal_system_conf() {
    local IFS=: dir f
    for dir in ${XDG_CONFIG_DIRS:-/etc/xdg} /usr/share; do
        for f in "$dir/xdg-desktop-portal/$(portal_desktop)-portals.conf" "$dir/xdg-desktop-portal/portals.conf"; do
            if [ -f "$f" ]; then echo "$f"; return 0; fi
        done
    done
}
picker_on() {
    local conf data
    conf="$(portal_conf)"
    data="${XDG_DATA_HOME:-$HOME/.local/share}"
    if [ ! -f "$data/xdg-desktop-portal/portals/$PORTAL_NAME.portal" ] ||
       [ ! -f "$data/dbus-1/services/org.freedesktop.impl.portal.desktop.rebreeze.service" ]; then
        echo "The picker is not installed yet – run ./files.sh install first." >&2
        exit 1
    fi
    if grep -qxF "$PORTAL_LINE" "$conf" 2>/dev/null; then
        echo "• The picker of ReBreeze Files is already on ($conf)"
        return 0
    fi
    mkdir -p "$(dirname "$conf")"
    if [ ! -f "$conf" ]; then
        # start from the system's settings for this desktop
        local system
        system="$(portal_system_conf)"
        { echo "$PORTAL_MADE"
          if [ -n "$system" ]; then cat "$system"; else printf '[preferred]\ndefault=%s\n' "$(portal_desktop)"; fi
        } >"$conf"
    fi
    # an own FileChooser line is kept as a comment and comes back with "off"
    sed -i "s|^\(org\.freedesktop\.impl\.portal\.FileChooser=.*\)|$PORTAL_OFF\1|" "$conf"
    if ! grep -q '^\[preferred\]' "$conf"; then printf '\n[preferred]\n' >>"$conf"; fi
    sed -i "/^\[preferred\]/a $PORTAL_MARK\n$PORTAL_LINE" "$conf"
    portal_restart
    echo "• Open and save dialogs of apps that use the desktop portal now come from ReBreeze Files ($conf)"
}
picker_off() {
    local conf
    conf="$(portal_conf)"
    if [ ! -f "$conf" ] || ! grep -qxF "$PORTAL_LINE" "$conf"; then
        echo "• The picker of ReBreeze Files is not on"
        return 0
    fi
    # only our own lines go; the file itself goes only when it is still just
    # what "on" made (the system's settings), not when it was edited since
    local rest system pristine=""
    rest="$(grep -vxF -e "$PORTAL_MARK" -e "$PORTAL_LINE" -e "$PORTAL_MADE" "$conf" | sed "s|^$PORTAL_OFF||")"
    system="$(portal_system_conf)"
    if [ -n "$system" ]; then
        [ "$rest" = "$(cat "$system")" ] && pristine=1
    else
        [ "$rest" = "$(printf '[preferred]\ndefault=%s' "$(portal_desktop)")" ] && pristine=1
    fi
    if [ -n "$pristine" ] && head -n1 "$conf" | grep -qxF "$PORTAL_MADE"; then
        rm -f "$conf"
        rmdir "$(dirname "$conf")" 2>/dev/null || true
    else
        printf '%s\n' "$rest" >"$conf"
    fi
    portal_restart
    echo "• Open and save dialogs come from KDE again"
}
picker_status() {
    local conf
    conf="$(portal_conf)"
    if grep -qxF "$PORTAL_LINE" "$conf" 2>/dev/null; then echo "on ($conf)"; else echo "off"; fi
}

build() { rebreeze_build apps/files "$BUILD"; }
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
        echo "• ReBreeze Files installed: $PREFIX/bin/rebreeze-files"
        echo "  its file picker for other apps: ./files.sh picker on (now $(picker_status))"
        ;;
    run)
        build
        # installed too: the desktop portal only accepts the app with its
        # .desktop file (else "Could not register app ID")
        install_build
        update-desktop-database "$PREFIX/share/applications" 2>/dev/null || true
        exec "$PREFIX/bin/rebreeze-files" "${@:2}"
        ;;
    picker)
        case "${2:-}" in
            on) picker_on ;;
            off) picker_off ;;
            status|"") picker_status ;;
            *) echo "usage: $0 picker on|off|status" >&2; exit 1 ;;
        esac
        ;;
    uninstall)
        # the portal must not ask for a picker that is gone
        picker_off >/dev/null
        rm -f "$PREFIX/bin/rebreeze-files" \
              "$PREFIX/share/dbus-1/services/org.freedesktop.impl.portal.desktop.rebreeze.service" \
              "$PREFIX/share/xdg-desktop-portal/portals/$PORTAL_NAME.portal" \
              "$PREFIX/share/applications/org.kde.rebreeze.files.desktop" \
              "$PREFIX/share/locale/de/LC_MESSAGES/rebreeze-files.mo"
        echo "• ReBreeze Files removed"
        ;;
    *) sed -n '2,10p' "$SELF"; exit 1 ;;
esac
