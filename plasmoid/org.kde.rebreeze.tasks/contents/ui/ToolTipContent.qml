/*
    Inhalt der Vorschau (Popup über der Taskleiste, siehe main.qml):
    laufende App: Live-Vorschau jedes Fensters (über PipeWire, wie bei KDE),
    Klick auf eine Vorschau holt das Fenster nach vorn, × schließt es. Spielt
    die App Medien ab, stehen darunter Titel und Steuerung. Nicht laufende
    Apps: nur der Name. Die Vorschauen laufen nur, solange das Popup offen ist.

    SPDX-License-Identifier: LGPL-2.1-or-later
*/
import QtQuick
import QtQuick.Layouts

import org.kde.kirigami as Kirigami
import org.kde.pipewire as PipeWire
import org.kde.plasma.components as PlasmaComponents
import org.kde.taskmanager as TaskManager

Item {
    id: tip

    property Item task: null
    property var tasksModel: null
    property var media: null        // MediaBackend.qml oder null
    property bool open: false
    // Fenster ausgewählt: Popup darf sich schließen
    signal done()
    // wird bei jedem Öffnen hochgezählt, damit Titel/Fensterliste frisch sind
    property int revision: 0

    readonly property bool isWindow: !!task && task.isWindow
    readonly property int windowCount: !isWindow ? 0 : (task.isGroup ? (task.model.ChildCount || 0) : 1)
    // Maus über dem Popup (dann bleibt es offen)
    readonly property bool hovered: hover.hovered
    HoverHandler { id: hover }
    readonly property int pad: Kirigami.Units.smallSpacing * 2
    readonly property real cardWidth: Kirigami.Units.gridUnit * 13
    readonly property real thumbHeight: Math.round(cardWidth * 9 / 16)
    // Player nur beim Öffnen suchen (die Suche geht die Player-Liste durch
    // und darf deshalb nicht in einer Bindung stehen)
    property var player: null
    function refresh() {
        revision++;
        player = isWindow && media ? (media.playerFor(task.launcherUrl, task.model.AppPid, task.appKeys()) || null)
                                   : null;
    }

    implicitWidth: layout.implicitWidth + pad * 2
    implicitHeight: layout.implicitHeight + pad * 2

    function childIndex(i) {
        return task.isGroup ? tasksModel.makeModelIndex(task.index, i) : task.modelIndex;
    }

    ColumnLayout {
        id: layout
        x: tip.pad
        y: tip.pad
        spacing: Kirigami.Units.smallSpacing * 2

        // nicht laufende App (angeheftet / startet): nur Name und Hinweis
        ColumnLayout {
            visible: !tip.isWindow
            spacing: 0
            PlasmaComponents.Label {
                text: tip.task ? (tip.task.model.AppName || tip.task.model.display || "") : ""
                font.weight: Font.DemiBold
            }
            PlasmaComponents.Label {
                text: tip.task && tip.task.isStartup ? i18n("Wird gestartet …")
                    : (tip.task && tip.task.model.GenericName ? tip.task.model.GenericName : "")
                visible: text !== ""
                opacity: 0.7
                font.pointSize: Kirigami.Theme.smallFont.pointSize
            }
        }

        RowLayout {
            visible: tip.isWindow
            spacing: Kirigami.Units.smallSpacing * 2
            Repeater {
                // Karten immer anlegen (damit der Tooltip gleich die richtige
                // Größe hat); nur der Bildstrom läuft erst, wenn er offen ist
                model: tip.windowCount
                delegate: windowCard
            }
        }

        Loader {
            Layout.fillWidth: true
            Layout.maximumWidth: layout.implicitWidth
            active: !!tip.player
            visible: active
            source: "MediaControls.qml"
            onLoaded: item.player = Qt.binding(() => tip.player)
        }
    }

    Component {
        id: windowCard

        Item {
            id: card
            required property int index
            readonly property var idx: tip.childIndex(index)
            readonly property string title: {
                tip.revision;
                return tip.tasksModel.data(idx, Qt.DisplayRole) || "";
            }
            readonly property var winIds: {
                tip.revision;
                return tip.tasksModel.data(idx, TaskManager.AbstractTasksModel.WinIdList) || [];
            }
            readonly property bool active: {
                tip.revision;
                return tip.tasksModel.data(idx, TaskManager.AbstractTasksModel.IsActive) === true;
            }

            implicitWidth: tip.cardWidth
            implicitHeight: header.height + Kirigami.Units.smallSpacing + tip.thumbHeight

            // Hover-Fläche wie in der Taskleiste
            Rectangle {
                anchors.fill: parent
                anchors.margins: -Kirigami.Units.smallSpacing
                radius: 8
                color: Kirigami.Theme.textColor
                opacity: cardMouse.containsMouse ? 0.08 : (card.active ? 0.04 : 0)
                Behavior on opacity { NumberAnimation { duration: 120 } }
            }

            MouseArea {
                id: cardMouse
                anchors.fill: parent
                anchors.margins: -Kirigami.Units.smallSpacing
                hoverEnabled: true
                acceptedButtons: Qt.LeftButton | Qt.MiddleButton
                onClicked: mouse => {
                    if (mouse.button === Qt.MiddleButton) {
                        tip.tasksModel.requestClose(card.idx);
                    } else {
                        tip.tasksModel.requestActivate(card.idx);
                        tip.done();
                    }
                }
            }

            RowLayout {
                id: header
                width: parent.width
                spacing: Kirigami.Units.smallSpacing
                Kirigami.Icon {
                    source: tip.task ? tip.task.model.decoration : ""
                    Layout.preferredWidth: Kirigami.Units.iconSizes.small
                    Layout.preferredHeight: Kirigami.Units.iconSizes.small
                }
                PlasmaComponents.Label {
                    Layout.fillWidth: true
                    text: card.title
                    elide: Text.ElideRight
                    font.weight: card.active ? Font.DemiBold : Font.Normal
                }
                PlasmaComponents.ToolButton {
                    icon.name: "window-close"
                    implicitWidth: Kirigami.Units.iconSizes.small + Kirigami.Units.smallSpacing * 2
                    implicitHeight: implicitWidth
                    opacity: cardMouse.containsMouse || hovered ? 1 : 0.5
                    onClicked: tip.tasksModel.requestClose(card.idx)
                }
            }

            Rectangle {
                id: thumbFrame
                y: header.height + Kirigami.Units.smallSpacing
                width: parent.width
                height: tip.thumbHeight
                radius: 6
                color: Qt.rgba(1, 1, 1, 0.04)
                border.width: 1
                border.color: Qt.rgba(1, 1, 1, 0.06)
                clip: true

                // ohne Vorschau (oder solange sie lädt): großes App-Symbol
                Kirigami.Icon {
                    anchors.centerIn: parent
                    width: Kirigami.Units.iconSizes.large
                    height: width
                    source: tip.task ? tip.task.model.decoration : ""
                    visible: !thumb.ready
                }

                TaskManager.ScreencastingRequest {
                    id: request
                    uuid: tip.open && card.winIds.length > 0 ? card.winIds[0] : ""
                }
                PipeWire.PipeWireSourceItem {
                    id: thumb
                    anchors.fill: parent
                    anchors.margins: 1
                    nodeId: request.nodeId
                    // nicht an „ready“ koppeln: bereit wird sie erst, wenn sie
                    // schon gezeichnet wird (bis dahin ist sie durchsichtig)
                }
            }
        }
    }
}
