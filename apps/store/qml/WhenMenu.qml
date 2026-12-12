/*
    "When should system updates be installed?" – for the setting "ask
    each time": right away, or at the next restart (safest: nothing
    changes under running programs). chosen(mode) with "now" or "restart".

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import QtQuick.Controls as QQC2

QQC2.Menu {
    id: menu
    signal chosen(string mode)
    QQC2.MenuItem {
        objectName: "installNow"
        text: i18n("Install now")
        icon.name: "run-build-install"
        onTriggered: menu.chosen("now")
    }
    QQC2.MenuItem {
        objectName: "installAtRestart"
        text: i18n("Install at the next restart")
        icon.name: "system-reboot"
        onTriggered: menu.chosen("restart")
    }
}
