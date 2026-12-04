/*
    Anthrazit-Taskleiste

    Eigene Taskleiste auf Basis von KDEs Task-Modell (org.kde.taskmanager).
    Alle Indikatoren sind in QML gezeichnet und animiert:
      - eine einzige Aktiv-Pille gleitet beim Fensterwechsel zur neuen App,
        die vordere Kante schneller als die hintere (dehnt sich wie bei Windows 11)
      - während eine App startet, fliegt eine kleine Pille unter ihr hin und her
      - neue/geschlossene Apps blenden weich ein/aus, die übrigen rücken nach

    SPDX-License-Identifier: LGPL-2.1-or-later
*/
import QtQuick
import QtQuick.Layouts

import org.kde.plasma.plasmoid
import org.kde.plasma.core as PlasmaCore
import org.kde.kirigami as Kirigami
import org.kde.taskmanager as TaskManager

PlasmoidItem {
    id: root

    readonly property bool vertical: Plasmoid.formFactor === PlasmaCore.Types.Vertical
    // Kantenlänge einer Schaltfläche = Panel-Dicke
    readonly property real cellSize: vertical ? width : height
    readonly property int animDuration: Plasmoid.configuration.animationDuration

    preferredRepresentation: fullRepresentation
    Plasmoid.constraintHints: Plasmoid.CanFillArea
    Plasmoid.backgroundHints: PlasmaCore.Types.NoBackground

    TaskManager.VirtualDesktopInfo { id: virtualDesktopInfo }
    TaskManager.ActivityInfo { id: activityInfo }

    TaskManager.TasksModel {
        id: tasksModelObject

        virtualDesktop: virtualDesktopInfo.currentDesktop
        activity: activityInfo.currentActivity
        screenGeometry: Plasmoid.containment.screenGeometry

        filterByVirtualDesktop: true
        filterByActivity: true
        filterByScreen: false
        // nicht true: minimierte Fenster gelten als „hidden“ und würden samt Icon verschwinden
        filterHidden: false

        groupMode: TaskManager.TasksModel.GroupApplications
        groupInline: false
        sortMode: TaskManager.TasksModel.SortManual
        separateLaunchers: false
        launchInPlace: true
        hideActivatedLaunchers: true
        taskReorderingEnabled: true

        launcherList: Plasmoid.configuration.launchers
        onLauncherListChanged: {
            if (Plasmoid.configuration.launchers.join() !== launcherList.join()) {
                Plasmoid.configuration.launchers = launcherList;
            }
        }
    }

    fullRepresentation: Item {
        id: content

        Layout.fillWidth: root.vertical
        Layout.fillHeight: !root.vertical
        // Anzahl der Plätze, weich nachgeführt. Beim Öffnen wächst die Leiste sofort
        // (die anderen Apps rücken zur Seite), beim Schließen erst, nachdem die
        // Schaltfläche ausgeflogen ist.
        property real slots: 0
        property bool growing: true
        Behavior on slots {
            SequentialAnimation {
                PauseAnimation { duration: content.growing ? 0 : root.animDuration }
                NumberAnimation { duration: root.animDuration; easing.type: Easing.OutCubic }
            }
        }
        Connections {
            target: taskList
            function onCountChanged() {
                content.growing = taskList.count >= content.slots;
                content.slots = taskList.count;
                Qt.callLater(content.resyncActive);
            }
        }
        Component.onCompleted: slots = taskList.count

        // Sicherheitsnetz: falls ein Wechsel kein Signal geliefert hat (z. B. wenn
        // ein Splash-Fenster durch das Hauptfenster ersetzt wird), die aktive
        // Schaltfläche direkt suchen.
        function resyncActive() {
            if (activeItem && activeItem.isActive && activeItem.index >= 0) return;
            const items = taskList.contentItem.children;
            for (let i = 0; i < items.length; ++i) {
                const it = items[i];
                if (it.isActive === true && it.index >= 0) {
                    activeItem = it;
                    return;
                }
            }
        }
        Connections {
            target: tasksModelObject
            function onDataChanged() { Qt.callLater(content.resyncActive); }
            function onRowsInserted() { Qt.callLater(content.resyncActive); }
            function onRowsRemoved() { Qt.callLater(content.resyncActive); }
        }

        Layout.minimumWidth: root.vertical ? 0 : slots * root.cellSize
        Layout.preferredWidth: Layout.minimumWidth
        Layout.maximumWidth: root.vertical ? Infinity : Layout.minimumWidth
        Layout.minimumHeight: root.vertical ? slots * root.cellSize : 0
        Layout.preferredHeight: Layout.minimumHeight
        Layout.maximumHeight: root.vertical ? Layout.minimumHeight : Infinity

        // Die Schaltfläche der aktiven App (oder null)
        property Item activeItem: null

        ListView {
            id: taskList
            anchors.fill: parent
            orientation: root.vertical ? ListView.Vertical : ListView.Horizontal
            interactive: false

            // Erst nach dem Aufbau beim Plasma-Start einfliegen lassen
            property bool ready: false
            // Kürzlich verschwundene Lade-Einträge {time, keys} (siehe Task.qml)
            property var recentStartups: []
            Timer { interval: 1500; running: true; onTriggered: taskList.ready = true }
            spacing: 0
            model: tasksModelObject

            delegate: Task {
                width: root.cellSize
                height: root.cellSize
                tasksModel: tasksModelObject
                listView: taskList
                vertical: root.vertical
                animDuration: root.animDuration
                iconScale: Plasmoid.configuration.iconScale
                onBecameActive: item => content.activeItem = item
                onBecameInactive: item => {
                    if (content.activeItem === item) content.activeItem = null;
                }
            }

            // Ein- und Ausflug steuert Task.qml (flyIn/flyOut).
            // Übrige Apps rücken weich zur Seite bzw. nach.
            displaced: Transition {
                NumberAnimation { properties: "x,y"; duration: root.animDuration; easing.type: Easing.OutCubic }
            }
        }

        // ---- Aktiv-Pille ----------------------------------------------------
        // Wechsel zur direkt benachbarten App: die Pille gleitet hinüber, die
        // Kante in Bewegungsrichtung läuft schneller, die hintere zieht nach.
        // Weiter entfernte App: an der alten Stelle zur Mitte zusammenschrumpfen,
        // an der neuen aus der Mitte in die Breite wachsen.
        Rectangle {
            id: activePill

            property Item target: null
            property bool slideEnabled: false
            property bool movingForward: true

            readonly property real pillLength: root.cellSize * 0.34
            // 0 = zu einem Punkt geschrumpft, 1 = volle Länge
            property real grow: 0
            readonly property real thickness: 3
            // Wird die Ziel-App geschlossen, ist target sofort null: dann an der
            // letzten Stelle bleiben und dort schrumpfen statt an den Rand zu springen.
            property real lastCenter: 0
            readonly property real targetCenter: target
                ? (root.vertical ? target.y + target.height / 2 - taskList.contentY
                                 : target.x + target.width / 2 - taskList.contentX)
                : lastCenter
            onTargetCenterChanged: if (target) lastCenter = targetCenter

            property real startEdge: targetCenter - pillLength * grow / 2
            property real endEdge: targetCenter + pillLength * grow / 2

            Behavior on startEdge {
                enabled: activePill.slideEnabled
                NumberAnimation {
                    duration: activePill.movingForward ? root.animDuration * 1.35 : root.animDuration * 0.75
                    easing.type: Easing.OutCubic
                }
            }
            Behavior on endEdge {
                enabled: activePill.slideEnabled
                NumberAnimation {
                    duration: activePill.movingForward ? root.animDuration * 0.75 : root.animDuration * 1.35
                    easing.type: Easing.OutCubic
                }
            }

            x: root.vertical ? 2 : startEdge
            y: root.vertical ? startEdge : content.height - thickness - 4
            width: root.vertical ? thickness : endEdge - startEdge
            height: root.vertical ? endEdge - startEdge : thickness
            radius: thickness / 2
            color: Kirigami.Theme.focusColor
            visible: grow > 0.01

            // Ziel, dessen Icon noch einfliegt: Pille erst nach der Landung zeigen
            property Item waitFor: null
            Connections {
                target: activePill.waitFor
                function onLandingChanged() {
                    const it = activePill.waitFor;
                    if (it && !it.landing) {
                        activePill.waitFor = null;
                        if (content.activeItem === it) activePill.retarget(it);
                    }
                }
            }

            function retarget(item) {
                hideTimer.stop();
                waitFor = null;
                if (item && item.landing) {
                    // alte Pille schon einmal einziehen, dann auf die Landung warten
                    waitFor = item;
                    swap.stop(); expand.stop();
                    if (grow > 0) shrink.restart();
                    return;
                }
                if (item === target && grow > 0 && !shrink.running) return;
                const visibleNow = target !== null && grow > 0.5 && !swap.running;
                const adjacent = visibleNow && item && Math.abs(item.index - target.index) === 1;
                if (adjacent) {
                    movingForward = item.index > target.index;
                    slideEnabled = true;
                    target = item;
                    slideEndTimer.restart();
                } else if (visibleNow) {
                    swap.nextTarget = item;
                    swap.restart();
                } else {
                    swap.stop();
                    shrink.stop();
                    slideEnabled = false;
                    if (target !== item) {
                        // nach einem Ladevorgang: dort weiterwachsen, wo die Lade-Pille endete
                        grow = item.handoffGrow || 0;
                        item.handoffGrow = 0;
                    }
                    target = item;
                    expand.restart();
                }
            }

            // Beim Wechsel wird die alte App kurz vor der neuen inaktiv. Erst
            // ausblenden, wenn danach wirklich keine App aktiv wird.
            Connections {
                target: content
                function onActiveItemChanged() {
                    if (content.activeItem) {
                        activePill.retarget(content.activeItem);
                    } else {
                        hideTimer.restart();
                    }
                }
            }
            Timer {
                id: hideTimer
                interval: 120
                onTriggered: {
                    content.resyncActive();
                    if (content.activeItem) return;
                    swap.stop(); expand.stop(); shrink.restart();
                }
            }
            Timer {
                id: slideEndTimer
                interval: root.animDuration * 1.4
                onTriggered: activePill.slideEnabled = false
            }

            NumberAnimation { id: expand; target: activePill; property: "grow"; to: 1; duration: root.animDuration * 0.8; easing.type: Easing.OutBack; easing.overshoot: 1.6 }
            NumberAnimation { id: shrink; target: activePill; property: "grow"; to: 0; duration: root.animDuration * 0.5; easing.type: Easing.InCubic }
            SequentialAnimation {
                id: swap
                property Item nextTarget: null
                NumberAnimation { target: activePill; property: "grow"; to: 0; duration: root.animDuration * 0.4; easing.type: Easing.InCubic }
                ScriptAction { script: { activePill.slideEnabled = false; activePill.target = swap.nextTarget; } }
                NumberAnimation { target: activePill; property: "grow"; to: 1; duration: root.animDuration * 0.8; easing.type: Easing.OutBack; easing.overshoot: 1.6 }
            }
        }
    }
}
