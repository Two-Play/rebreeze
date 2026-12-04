/*
    Zugriff auf KDEs Taskleisten-Logik, die wir nicht nachbauen wollen:
      - SmartLauncher: Fortschritt und Zähler, die Apps über das
        Unity-LauncherEntry-Protokoll melden, plus Fortschritt von
        Hintergrund-Aufgaben (Kopieren in Dolphin, Downloads …)
      - Backend: Sprunglisten, Orte und zuletzt verwendete Dateien
    Wird nur geladen, wenn die Bibliothek verfügbar ist (sonst fehlen diese
    Funktionen einfach).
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
