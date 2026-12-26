#!/usr/bin/env bash
# ReBreeze – lock screen and log-out dialog in the look of the sign-in screen.
#
#   ./lockscreen.sh enable    install and switch on (from the next sign-in)
#   ./lockscreen.sh disable   switch off and remove, Plasma's own come back
#   ./lockscreen.sh status    what is installed, and what the running session uses
#   ./lockscreen.sh test [folder for screenshots]
#                             try it in a throw-away session; locks nothing
#
# No sudo, nothing outside the home folder. Plasma (6.8) takes the lock screen
# and the log-out dialog from its shell package; which one is a setting that
# the desktop itself (plasmashell: panels, widgets) reads too. So that setting
# is NOT changed. Instead only the two programs that show these screens get
# the name of our package (the variable PLASMA_DEFAULT_SHELL):
#   • the lock screen's greeter is started by KWin: a systemd drop-in for
#     plasma-kwin_wayland.service
#   • the log-out dialog is started over D-Bus: a service file of the user
# Both go through a small guard that checks, at every sign-in, that the
# package is there and that Plasma is still the version it was tried with;
# if not, Plasma's own screens are used. See docs/lock-screen.md.
set -euo pipefail
cd "$(dirname "$(readlink -f "$0")")"

ID=org.kde.rebreeze.lockscreen
SRC="shell/$ID"
CONF="${XDG_CONFIG_HOME:-$HOME/.config}"
DATA="${XDG_DATA_HOME:-$HOME/.local/share}"
PKG="$DATA/plasma/shells/$ID"
STATE="$DATA/rebreeze/lockscreen"
DROPIN_DIR="$CONF/systemd/user/plasma-kwin_wayland.service.d"
DROPIN="$DROPIN_DIR/rebreeze-lockscreen.conf"
DBUS_FILE="$DATA/dbus-1/services/org.kde.LogoutPrompt.service"
MO="$DATA/locale/de/LC_MESSAGES/rebreeze-lockscreen.mo"
RC="$CONF/plasmashellrc"
TESTED=$(sed -n 's/.*"X-ReBreeze-TestedPlasma": *"\([^"]*\)".*/\1/p' "$SRC/metadata.json")

usage() { sed -n '2,9p' "$0"; }

plasma_series() {   # "6.8" from "plasmashell 6.8.4"
    # "offscreen": the question must not need a display (the guard asks before KWin runs)
    QT_QPA_PLATFORM=offscreen plasmashell --version 2>/dev/null | sed -n 's/.* \([0-9][0-9]*\.[0-9][0-9]*\).*/\1/p' | head -1
}
greeter() {
    local g
    for g in "${REBREEZE_GREETER:-}" /usr/libexec/kscreenlocker_greet /usr/lib64/libexec/kscreenlocker_greet \
             /usr/lib/libexec/kscreenlocker_greet /usr/lib/*/libexec/kscreenlocker_greet; do
        [[ -n "$g" && -x "$g" ]] && { echo "$g"; return; }
    done
    return 1
}
# Plasma's own D-Bus service file of the log-out dialog (not ours)
system_logout_service() {
    local d IFS=:
    for d in ${XDG_DATA_DIRS:-/usr/local/share:/usr/share}; do
        [[ -f "$d/dbus-1/services/org.kde.LogoutPrompt.service" ]] && { echo "$d/dbus-1/services/org.kde.LogoutPrompt.service"; return; }
    done
    return 1
}
# value of ShellPackage in plasmashellrc, group [Shell] (empty: not set)
shell_package() {
    [[ -f "$RC" ]] || return 0
    sed -n '/^\[Shell\]$/,/^\[/ s/^ShellPackage=//p' "$RC" | head -1
}
has_shell_package_key() {
    [[ -f "$RC" ]] && sed -n '/^\[Shell\]$/,/^\[/p' "$RC" | grep -q '^ShellPackage='
}

write_guard() {
    # $1: greeter  $2: Plasma's log-out program (may be empty)
    mkdir -p "$STATE"
    cat >"$STATE/guard" <<EOF
#!/bin/sh
# ReBreeze lock screen: decides at every sign-in whether the ReBreeze screens
# are used. Written by lockscreen.sh enable, removed by lockscreen.sh disable.
#   guard env      for KWin (lock screen): writes the environment file
#   guard logout   starts Plasma's log-out dialog, with or without our package
ID=$ID
PKG='$PKG'
STATE='$STATE'
RC='$RC'
SWITCH='$CONF/rebreezerc'
GREETER='$1'
LOGOUT='$2'
TESTED='$TESTED'
fits() {
    [ -f "\$PKG/metadata.json" ] && [ -f "\$PKG/contents/lockscreen/LockScreen.qml" ] || return 1
    # another shell package is set for the desktop: leave everything to it
    if [ -f "\$RC" ] && sed -n '/^\[Shell\]\$/,/^\[/p' "\$RC" | grep -q '^ShellPackage=.'; then return 1; fi
    # switched off in the settings app (Lock screen > ReBreeze lock screen)
    if [ -f "\$SWITCH" ] && sed -n '/^\[LockScreen\]\$/,/^\[/p' "\$SWITCH" | grep -q '^Enabled=false\$'; then return 1; fi
    # Plasma changed since it was last looked at: only the series it was tried with
    now=\$(stat -c '%s %Y' "\$GREETER" 2>/dev/null) || return 1
    if [ "\$now" != "\$(cat "\$STATE/greeter" 2>/dev/null)" ]; then
        series=\$(QT_QPA_PLATFORM=offscreen plasmashell --version 2>/dev/null | sed -n 's/.* \([0-9][0-9]*\.[0-9][0-9]*\).*/\1/p' | head -1)
        [ "\$series" = "\$TESTED" ] || return 1
        echo "\$now" >"\$STATE/greeter"
    fi
    return 0
}
case "\$1" in
    env)
        out="\${XDG_RUNTIME_DIR:-/run/user/\$(id -u)}/rebreeze-lockscreen.env"
        if fits; then echo "PLASMA_DEFAULT_SHELL=\$ID" >"\$out"; else : >"\$out"; fi
        ;;
    logout)
        shift
        [ -x "\$LOGOUT" ] || exit 1
        if fits && [ -f "\$PKG/contents/logout/Logout.qml" ]; then
            PLASMA_DEFAULT_SHELL=\$ID exec "\$LOGOUT" "\$@"
        fi
        exec "\$LOGOUT" "\$@"
        ;;
    check) fits ;;
esac
EOF
    chmod +x "$STATE/guard"
}

enable() {
    local series g svc logout_bin value
    [[ -f "$SRC/contents/lockscreen/LockScreen.qml" ]] || { echo "Package missing: $SRC" >&2; exit 1; }
    g=$(greeter) || { echo "Plasma's lock screen program (kscreenlocker_greet) was not found." >&2; exit 1; }
    series=$(plasma_series)
    if [[ "$series" != "$TESTED" ]]; then
        echo "This lock screen was made for and tried with Plasma $TESTED; here is Plasma ${series:-unknown}." >&2
        echo "The greeter's interface changes between versions, and a lock screen that does not fit" >&2
        echo "could keep you from unlocking. Nothing was changed." >&2
        exit 1
    fi
    if ! grep -aq PLASMA_DEFAULT_SHELL "$g"; then
        echo "This Plasma does not take its lock screen from a shell package. Nothing was changed." >&2
        exit 1
    fi
    value=$(shell_package)
    if [[ -n "$value" && "$value" != org.kde.plasma.desktop ]]; then
        echo "plasmashellrc names another desktop shell ($value); the ReBreeze lock screen" >&2
        echo "only works with Plasma's desktop shell. Nothing was changed." >&2
        exit 1
    fi

    mkdir -p "$STATE"
    # The one setting that may have to change: ShellPackage written out with
    # its default value (or empty) hides the variable the two programs get.
    # Backed up first, and put back by "disable".
    if has_shell_package_key && [[ ! -f "$STATE/backup/plasmashellrc" ]]; then
        mkdir -p "$STATE/backup"
        cp -a "$RC" "$STATE/backup/plasmashellrc"
        printf '%s' "$value" >"$STATE/backup/ShellPackage"
        echo "• Backup: $STATE/backup/plasmashellrc"
    fi
    if has_shell_package_key; then
        sed -i '/^\[Shell\]$/,/^\[/ { /^ShellPackage=/d }' "$RC"
        echo "• plasmashellrc: ShellPackage=$value (the default, written out) removed"
    fi

    # the package: only what Plasma loads, no tests
    rm -rf --one-file-system "$PKG"
    mkdir -p "$PKG"
    cp -r "$SRC/metadata.json" "$SRC/contents" "$PKG/"
    if command -v msgfmt >/dev/null 2>&1; then
        mkdir -p "$(dirname "$MO")"
        msgfmt -o "$MO" translations/de/LC_MESSAGES/rebreeze-lockscreen.po
    else
        echo "  Note: msgfmt (gettext) is missing – the lock screen stays in English."
    fi

    logout_bin=""
    if svc=$(system_logout_service); then
        logout_bin=$(sed -n 's/^Exec=\([^ ]*\).*/\1/p' "$svc" | head -1)
    fi
    write_guard "$g" "$logout_bin"
    stat -c '%s %Y' "$g" >"$STATE/greeter"

    mkdir -p "$DROPIN_DIR"
    cat >"$DROPIN" <<EOF
# ReBreeze lock screen (./lockscreen.sh): the greeter that KWin starts takes
# the lock screen from the package $ID.
# The guard writes the variable only if package and Plasma version fit.
[Service]
ExecStartPre=-"$STATE/guard" env
EnvironmentFile=-%t/rebreeze-lockscreen.env
EOF
    if [[ -n "$logout_bin" && -f "$SRC/contents/logout/Logout.qml" ]]; then
        mkdir -p "$(dirname "$DBUS_FILE")"
        printf '# ReBreeze log-out dialog (./lockscreen.sh); Plasma'"'"'s own: %s\n[D-BUS Service]\nName=org.kde.LogoutPrompt\nExec="%s" logout\n' \
            "$svc" "$STATE/guard" >"$DBUS_FILE"
        echo "• Log-out dialog: $DBUS_FILE"
    fi
    systemctl --user daemon-reload 2>/dev/null || true

    echo "• Lock screen installed: $PKG"
    echo "• Switched on with: $DROPIN"
    echo "The running session keeps Plasma's lock screen; the new one shows after the next sign-in."
    echo "Back: ./lockscreen.sh disable.  If unlocking should ever fail: Ctrl+Alt+F3, sign in there,"
    echo "then: loginctl unlock-session   (and ./lockscreen.sh disable)."
}

disable() {
    rm -f "$DROPIN" "$DBUS_FILE" "$MO"
    rmdir "$DROPIN_DIR" 2>/dev/null || true
    rmdir "$(dirname "$DBUS_FILE")" 2>/dev/null || true
    # put the removed setting back, unless something else set it meanwhile
    if [[ -f "$STATE/backup/ShellPackage" ]] && ! has_shell_package_key; then
        local value
        value=$(cat "$STATE/backup/ShellPackage")
        if [[ -f "$RC" ]] && grep -q '^\[Shell\]$' "$RC"; then
            sed -i "/^\[Shell\]\$/a ShellPackage=$value" "$RC"
        else
            printf '\n[Shell]\nShellPackage=%s\n' "$value" >>"$RC"
        fi
        echo "• plasmashellrc: ShellPackage=$value is back"
    fi
    rm -rf --one-file-system "$PKG" "$STATE"
    rmdir "$DATA/rebreeze" 2>/dev/null || true
    systemctl --user daemon-reload 2>/dev/null || true
    echo "• ReBreeze lock screen and log-out dialog removed; Plasma's own are used from the next sign-in."
}

status() {
    local series pid value
    series=$(plasma_series)
    echo "Plasma ${series:-unknown} (tried with: $TESTED)"
    if [[ -f "$PKG/contents/lockscreen/LockScreen.qml" && -f "$DROPIN" ]]; then
        echo "Lock screen: installed and switched on"
        if [[ -x "$STATE/guard" ]] && "$STATE/guard" check; then
            echo "  the guard agrees: package and Plasma version fit"
        else
            echo "  the guard refuses (switched off in the settings, Plasma version, package or another desktop shell):"
            echo "  Plasma's own lock screen is used"
        fi
    elif [[ -d "$PKG" ]]; then
        echo "Lock screen: installed, but not switched on (run ./lockscreen.sh enable)"
    else
        echo "Lock screen: not installed"
    fi
    [[ -f "$DBUS_FILE" ]] && echo "Log-out dialog: switched on" || echo "Log-out dialog: Plasma's own"
    value=$(shell_package)
    [[ -n "$value" ]] && echo "plasmashellrc names the desktop shell: $value"
    # what the running KWin hands to the greeter (reads only this user's own process)
    pid=$(pgrep -u "$(id -u)" -x kwin_wayland 2>/dev/null | head -1 || true)
    if [[ -n "$pid" && -r "/proc/$pid/environ" ]]; then
        if tr '\0' '\n' <"/proc/$pid/environ" | grep -qx "PLASMA_DEFAULT_SHELL=$ID"; then
            echo "This session: locks with the ReBreeze lock screen"
        else
            echo "This session: locks with Plasma's lock screen (a change shows after the next sign-in)"
        fi
    fi
    return 0
}

case "${1:-}" in
    enable) enable ;;
    disable) disable ;;
    status) status ;;
    test) shift; exec "$SRC/tests/run.sh" "$@" ;;
    -h|--help) usage ;;
    *) usage; exit 1 ;;
esac
