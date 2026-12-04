/*
    Access to KDE's taskbar logic, which we don't want to reimplement:
      - SmartLauncher: progress and counters that apps report via the
        Unity LauncherEntry protocol, plus progress of background tasks
        (copying in Dolphin, downloads …)
      - Backend: jump lists, places and recently used files
    Only loaded if the library is available (otherwise these functions are
    simply missing).
    SPDX-License-Identifier: LGPL-2.1-or-later
*/
import QtQuick
import plasma.applet.org.kde.plasma.taskmanager as KdeTasks

Item {
    readonly property alias backend: kdeBackend

    KdeTasks.Backend { id: kdeBackend }

    Component {
        id: smartComponent
        KdeTasks.SmartLauncherItem {}
    }

    function smartLauncher(url, parent) {
        return smartComponent.createObject(parent, { launcherUrl: url });
    }
}
