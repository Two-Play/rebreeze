/*
    The start page: the recently opened models as tiles with a small
    picture of each, and the button to open a file. Without recent files
    it shows a large symbol and the one button that matters.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import ReBreeze.ModelViewer
import ReBreeze.Ui
import ReBreeze.Ui.Native as Native

Item {
    id: page
    objectName: "startPage"
    signal openRequested()
    signal recentMenu(var entry, Item tile)

    readonly property var recent: Viewer.recentFiles
    readonly property bool empty: recent.length === 0

    // ---- no recent files --------------------------------------------------------
    ColumnLayout {
        objectName: "emptyState"
        anchors.centerIn: parent
        width: Math.min(parent.width - Kirigami.Units.gridUnit * 2, Kirigami.Units.gridUnit * 26)
        visible: page.empty
        spacing: Kirigami.Units.largeSpacing

        Kirigami.Icon {
            source: Native.Icons.symbolic("shape-cuboid")
            isMask: Native.Icons.monochrome(source)
            color: Style.subText
            Layout.preferredWidth: Kirigami.Units.iconSizes.enormous
            Layout.preferredHeight: Kirigami.Units.iconSizes.enormous
            Layout.alignment: Qt.AlignHCenter
        }
        Kirigami.Heading {
            text: i18n("No model open")
            level: 2
            Layout.alignment: Qt.AlignHCenter
        }
        QQC2.Label {
            text: i18n("Open a 3D file – glTF, GLB, OBJ, STL, PLY or FBX – or drop one here.")
            color: Style.subText
            wrapMode: Text.Wrap
            horizontalAlignment: Text.AlignHCenter
            Layout.fillWidth: true
        }
        AccentButton {
            objectName: "openButton"
            text: i18n("Open file")
            icon.name: "document-open"
            Layout.alignment: Qt.AlignHCenter
            Layout.topMargin: Kirigami.Units.largeSpacing
            onClicked: page.openRequested()
        }
        QQC2.Button {
            objectName: "restoreRecent"
            visible: Viewer.canRestoreRecent
            text: i18n("The list was cleared – bring it back")
            icon.name: "edit-undo"
            flat: true
            Layout.alignment: Qt.AlignHCenter
            onClicked: Viewer.restoreRecent()
        }
    }

    // ---- recent files -------------------------------------------------------------
    QQC2.ScrollView {
        id: scroll
        anchors.fill: parent
        visible: !page.empty
        contentWidth: availableWidth
        QQC2.ScrollBar.horizontal.policy: QQC2.ScrollBar.AlwaysOff

        ColumnLayout {
            id: column
            readonly property real side: Kirigami.Units.gridUnit * 2
            x: side
            width: scroll.availableWidth - side * 2
            spacing: Kirigami.Units.largeSpacing

            RowLayout {
                Layout.fillWidth: true
                Layout.topMargin: Kirigami.Units.gridUnit * 1.5
                spacing: Kirigami.Units.largeSpacing
                Kirigami.Heading {
                    text: i18n("Recent files")
                    level: 1
                    font.weight: Font.DemiBold
                    Layout.fillWidth: true
                }
                AccentButton {
                    objectName: "openButtonRecent"
                    text: i18n("Open file")
                    icon.name: "document-open"
                    onClicked: page.openRequested()
                }
            }
            QQC2.Label {
                text: i18n("Turn models around, light them and play their animations. Drop a file anywhere to open it.")
                color: Style.subText
                wrapMode: Text.Wrap
                Layout.fillWidth: true
            }

            Flow {
                id: flow
                objectName: "recentFlow"
                Layout.fillWidth: true
                Layout.topMargin: Kirigami.Units.largeSpacing
                spacing: Kirigami.Units.largeSpacing
                // as many columns as fit, the tiles share the width
                readonly property int columns: Math.max(1, Math.floor((width + spacing) / (Kirigami.Units.gridUnit * 10 + spacing)))
                readonly property real tileWidth: (width - spacing * (columns - 1)) / columns

                Repeater {
                    model: page.recent
                    delegate: QQC2.AbstractButton {
                        id: tile
                        required property var modelData
                        required property int index
                        objectName: "recent-" + index
                        width: flow.tileWidth
                        height: width * 0.72 + Kirigami.Units.gridUnit * 3.2
                        hoverEnabled: true
                        activeFocusOnTab: true
                        opacity: modelData.exists ? 1 : 0.55
                        Accessible.name: modelData.name
                        QQC2.ToolTip.text: modelData.exists ? modelData.folder + "/" + modelData.name : i18n("“%1” no longer exists.", modelData.name)
                        QQC2.ToolTip.visible: hovered
                        QQC2.ToolTip.delay: Kirigami.Units.toolTipDelay * 2
                        onClicked: if (modelData.exists) Viewer.open(modelData.url)

                        TapHandler {
                            acceptedButtons: Qt.RightButton
                            onTapped: page.recentMenu(tile.modelData, tile)
                        }

                        background: CardBackground { control: tile }
                        contentItem: ColumnLayout {
                            spacing: Kirigami.Units.smallSpacing
                            Rectangle {
                                Layout.fillWidth: true
                                Layout.fillHeight: true
                                Layout.margins: Kirigami.Units.smallSpacing * 1.5
                                Layout.bottomMargin: 0
                                radius: Style.radius
                                color: Style.dark ? "#262626" : "#ececec"
                                clip: true
                                Image {
                                    id: thumb
                                    anchors.fill: parent
                                    source: tile.modelData.thumbnail
                                    fillMode: Image.PreserveAspectCrop
                                    cache: false
                                    asynchronous: true
                                    visible: status === Image.Ready
                                }
                                Kirigami.Icon {
                                    anchors.centerIn: parent
                                    width: Kirigami.Units.iconSizes.large
                                    height: width
                                    visible: !thumb.visible
                                    source: Native.Icons.symbolic("shape-cuboid")
                                    isMask: Native.Icons.monochrome(source)
                                    color: Style.subText
                                }
                                // the format in the corner
                                Rectangle {
                                    anchors.left: parent.left
                                    anchors.bottom: parent.bottom
                                    anchors.margins: Kirigami.Units.smallSpacing
                                    width: formatLabel.implicitWidth + Kirigami.Units.smallSpacing * 2
                                    height: formatLabel.implicitHeight + 2
                                    radius: Style.radiusSmall
                                    color: Style.alpha("black", 0.45)
                                    QQC2.Label {
                                        id: formatLabel
                                        anchors.centerIn: parent
                                        text: tile.modelData.format
                                        color: "white"
                                        font.pointSize: Kirigami.Theme.smallFont.pointSize
                                    }
                                }
                            }
                            QQC2.Label {
                                textFormat: Text.PlainText
                                text: tile.modelData.name
                                elide: Text.ElideMiddle
                                Layout.fillWidth: true
                                Layout.leftMargin: Kirigami.Units.smallSpacing * 2
                                Layout.rightMargin: Kirigami.Units.smallSpacing * 2
                            }
                            QQC2.Label {
                                textFormat: Text.PlainText
                                text: tile.modelData.exists ? (tile.modelData.when !== "" ? i18nc("folder · when", "%1 · %2", tile.modelData.folder, tile.modelData.when) : tile.modelData.folder)
                                                            : i18n("No longer there")
                                color: Style.subText
                                elide: Text.ElideMiddle
                                font.pointSize: Kirigami.Theme.smallFont.pointSize
                                Layout.fillWidth: true
                                Layout.leftMargin: Kirigami.Units.smallSpacing * 2
                                Layout.rightMargin: Kirigami.Units.smallSpacing * 2
                                Layout.bottomMargin: Kirigami.Units.smallSpacing * 2
                            }
                        }
                    }
                }
            }

            QQC2.Button {
                objectName: "clearRecent"
                text: i18n("Clear the list")
                icon.name: "edit-clear-history"
                flat: true
                Layout.alignment: Qt.AlignLeft
                Layout.topMargin: Kirigami.Units.smallSpacing
                Layout.bottomMargin: Kirigami.Units.gridUnit
                onClicked: Viewer.clearRecent()
            }
        }
    }
}
