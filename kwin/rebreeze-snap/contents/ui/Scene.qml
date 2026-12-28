/*
    ReBreeze snap layouts: what the effect shows on one screen while the
    flyout or the assist is open. An effect with a scene of its own
    replaces the picture of the screen, so the scene first shows the
    desktop as it is (every window of this screen where it stands, as KWin's
    tile editor does) and the flyout or the assist on top.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import org.kde.kwin as KWinComponents
import org.kde.plasma.components as PlasmaComponents
import "../code/layouts.js" as Layouts

FocusScope {
    id: scene

    // main.qml
    required property QtObject snap
    readonly property var screen: KWinComponents.SceneView.screen
    readonly property bool mine: snap.screen === screen

    focus: true
    Keys.onPressed: (event) => snap.keyPressed(event)

    Kirigami.Theme.colorSet: Kirigami.Theme.Window
    Kirigami.Theme.inherit: false

    // from global pixels to this scene
    function local(rect) {
        return Qt.rect(rect.x - screen.geometry.x, rect.y - screen.geometry.y, rect.width, rect.height);
    }

    Item {
        id: desktop
        anchors.fill: parent
        Rectangle {
            anchors.fill: parent
            color: "black"
        }
        Repeater {
            model: KWinComponents.WindowFilterModel {
                activity: KWinComponents.Workspace.currentActivity
                desktop: KWinComponents.Workspace.currentDesktop
                screenName: scene.screen.name
                windowModel: KWinComponents.WindowModel {}
            }
            KWinComponents.WindowThumbnail {
                required property var window
                wId: window.internalId
                x: window.x - scene.screen.geometry.x
                y: window.y - scene.screen.geometry.y
                width: window.width
                height: window.height
                z: window.stackingOrder
                visible: !window.minimized
            }
        }
    }

    // a click beside the flyout or the assist closes it
    MouseArea {
        anchors.fill: parent
        acceptedButtons: Qt.AllButtons
        onClicked: scene.snap.dismiss()
    }

    // ---- the flyout ------------------------------------------------------------------------
    Loader {
        active: scene.mine && scene.snap.mode === "picker" && scene.snap.target
        sourceComponent: GlassPanel {
            id: picker
            readonly property var w: scene.snap.target
            // below the title bar, at the right where the maximise button is
            readonly property real bar: Math.max(0, w.clientGeometry.y - w.frameGeometry.y)
            backdrop: desktop
            width: grid.implicitWidth + 2 * Kirigami.Units.largeSpacing
            height: grid.implicitHeight + 2 * Kirigami.Units.largeSpacing
            x: Math.round(Math.max(8, Math.min(scene.width - width - 8,
                   w.x + w.width - scene.screen.geometry.x - width - Kirigami.Units.gridUnit)))
            y: Math.round(Math.max(8, Math.min(scene.height - height - 8,
                   w.y - scene.screen.geometry.y + (bar > 0 ? bar : Kirigami.Units.gridUnit * 2) + 4)))

            MouseArea {
                // clicks between the pictures do not close the flyout
                anchors.fill: parent
                acceptedButtons: Qt.AllButtons
            }
            LayoutGrid {
                id: grid
                anchors.centerIn: parent
                layouts: scene.snap.pickerLayouts
                columns: Layouts.columnsFor(layouts.length)
                tileWidth: 104
                tileHeight: Math.round(tileWidth * Math.max(0.5, Math.min(1.5, scene.height / Math.max(1, scene.width))))
                spacing: 12
                currentLayout: scene.snap.pickLayout
                currentZone: scene.snap.pickZone
                keyboardFocus: scene.snap.keyboardUsed
                onHovered: (layout, zone) => {
                    scene.snap.keyboardUsed = false;
                    scene.snap.pickLayout = layout;
                    scene.snap.pickZone = zone;
                }
                onChosen: (layout, zone) => scene.snap.pick(layout, zone)
            }
        }
    }

    // ---- the assist --------------------------------------------------------------------------
    // the areas that come after the one that is being filled
    Repeater {
        model: scene.mine && scene.snap.mode === "assist" ? Math.max(0, scene.snap.assistZones.length - 1) : 0
        Rectangle {
            required property int index
            readonly property rect r: scene.local(scene.snap.assistZones[index + 1].rect)
            x: r.x + 10
            y: r.y + 10
            width: r.width - 20
            height: r.height - 20
            radius: 12
            color: Qt.alpha(Kirigami.Theme.backgroundColor, 0.35)
            border.width: 1
            border.color: Qt.alpha(Kirigami.Theme.textColor, 0.35)
        }
    }
    Loader {
        active: scene.mine && scene.snap.mode === "assist" && scene.snap.assistZones.length > 0
        sourceComponent: GlassPanel {
            id: assist
            readonly property rect r: scene.local(scene.snap.assistZones[0].rect)
            readonly property var windows: scene.snap.assistCandidates
            backdrop: desktop
            x: r.x + 10
            y: r.y + 10
            width: r.width - 20
            height: r.height - 20

            // as many columns as make the pictures largest
            readonly property real innerWidth: width - 2 * Kirigami.Units.largeSpacing
            readonly property real innerHeight: height - title.height - 3 * Kirigami.Units.largeSpacing
            readonly property int columns: {
                const n = Math.max(1, windows.length);
                let best = 1, bestSize = 0;
                for (let c = 1; c <= n; ++c) {
                    const rows = Math.ceil(n / c);
                    const cw = innerWidth / c;
                    const size = Math.min(cw, (innerHeight / rows) * 1.5);
                    if (size > bestSize + 0.5) {
                        bestSize = size;
                        best = c;
                    }
                }
                return best;
            }
            readonly property real cellWidth: Math.max(96, Math.min(Kirigami.Units.gridUnit * 18, Math.floor(innerWidth / columns)))
            readonly property real cellHeight: Math.round(cellWidth / 1.5)
            onColumnsChanged: scene.snap.assistColumns = columns
            Component.onCompleted: scene.snap.assistColumns = columns

            MouseArea {
                anchors.fill: parent
                acceptedButtons: Qt.AllButtons
            }
            PlasmaComponents.Label {
                id: title
                anchors.top: parent.top
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.margins: Kirigami.Units.largeSpacing
                text: i18nd("rebreeze-windows", "Choose a window for this area")
                elide: Text.ElideRight
                textFormat: Text.PlainText
                font.weight: Font.DemiBold
            }
            GridView {
                id: view
                anchors.top: title.bottom
                anchors.topMargin: Kirigami.Units.largeSpacing
                anchors.bottom: parent.bottom
                anchors.bottomMargin: Kirigami.Units.largeSpacing
                anchors.horizontalCenter: parent.horizontalCenter
                width: Math.min(assist.innerWidth, assist.cellWidth * assist.columns)
                clip: true
                model: assist.windows
                cellWidth: assist.cellWidth
                cellHeight: assist.cellHeight
                currentIndex: scene.snap.assistCurrent
                highlightFollowsCurrentItem: true
                boundsBehavior: Flickable.StopAtBounds
                delegate: Item {
                    id: cell
                    required property int index
                    required property var modelData
                    readonly property bool current: scene.snap.assistCurrent === index
                    width: view.cellWidth
                    height: view.cellHeight
                    Accessible.role: Accessible.Button
                    Accessible.name: modelData.caption

                    Rectangle {
                        anchors.fill: parent
                        anchors.margins: 4
                        radius: 8
                        color: cell.current || hover.containsMouse ? Qt.alpha(Kirigami.Theme.highlightColor, cell.current ? 0.22 : 0.12)
                                                                  : "transparent"
                        border.width: cell.current ? 2 : 0
                        border.color: Kirigami.Theme.highlightColor
                    }
                    ColumnLayout {
                        anchors.fill: parent
                        anchors.margins: 12
                        spacing: 6
                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 6
                            Kirigami.Icon {
                                Layout.preferredWidth: Kirigami.Units.iconSizes.small
                                Layout.preferredHeight: Kirigami.Units.iconSizes.small
                                source: cell.modelData.icon
                            }
                            PlasmaComponents.Label {
                                Layout.fillWidth: true
                                text: cell.modelData.caption
                                elide: Text.ElideRight
                                textFormat: Text.PlainText
                                maximumLineCount: 1
                            }
                        }
                        Item {
                            id: box
                            Layout.fillWidth: true
                            Layout.fillHeight: true
                            readonly property real scale: Math.min(width / Math.max(1, cell.modelData.width),
                                                                   height / Math.max(1, cell.modelData.height))
                            KWinComponents.WindowThumbnail {
                                anchors.centerIn: parent
                                width: Math.round(cell.modelData.width * box.scale)
                                height: Math.round(cell.modelData.height * box.scale)
                                wId: cell.modelData.internalId
                            }
                        }
                    }
                    MouseArea {
                        id: hover
                        anchors.fill: parent
                        hoverEnabled: true
                        onClicked: scene.snap.assistPick(cell.modelData)
                    }
                }
            }
        }
    }
}
