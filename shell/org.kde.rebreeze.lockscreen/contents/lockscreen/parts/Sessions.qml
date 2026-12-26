/*
    What the session allows (sleep, restart, shut down, switch user) and the
    actions themselves, from Plasma's session management.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import org.kde.plasma.private.sessions

QtObject {
    id: part

    readonly property bool canSuspend: management.canSuspend
    readonly property bool canHibernate: management.canHibernate
    readonly property bool canReboot: management.canReboot
    readonly property bool canShutdown: management.canShutdown
    readonly property bool canSwitchUser: management.canSwitchUser
    signal aboutToSuspend()

    function suspend() { management.suspend(); }
    function hibernate() { management.hibernate(); }
    function switchUser() { management.switchUser(); }
    // asked on the lock screen already: no second question behind the lock
    function reboot() { management.requestReboot(SessionManagement.Skip); }
    function shutdown() { management.requestShutdown(SessionManagement.Skip); }

    property SessionManagement management: SessionManagement {
        onAboutToSuspend: part.aboutToSuspend()
    }
}
