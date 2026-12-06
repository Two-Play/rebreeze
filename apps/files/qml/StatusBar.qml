/*
    Status bar: how many items, how many selected and how big they are; on
    the right the switch between details and large icons, like the
    Explorer.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import ReBreeze.Files
import ReBreeze.Ui

RowLayout {
    id: status

    required property Item tab
    readonly property var folder: tab.folder

    implicitHeight: Math.round(Kirigami.Units.gridUnit * 1.6)
    spacing: Kirigami.Units.largeSpacing

    QQC2.Label {
        Layout.leftMargin: Kirigami.Units.largeSpacing * 1.5
        visible: !status.tab.isHome
        text: i18np("%1 item", "%1 items", status.folder.count)
        font: Kirigami.Theme.smallFont
        color: Style.subText
    }
    Rectangle {
        visible: !status.tab.isHome && status.folder.selectionCount > 0
        implicitWidth: 1
        implicitHeight: parent.height * 0.5
        color: Style.separator
    }
    QQC2.Label {
        visible: !status.tab.isHome && status.folder.selectionCount > 0
        text: status.folder.selectionSize
            ? i18np("%1 item selected  %2", "%1 items selected  %2", status.folder.selectionCount, status.folder.selectionSize)
            : i18np("%1 item selected", "%1 items selected", status.folder.selectionCount)
        font: Kirigami.Theme.smallFont
        color: Style.subText
    }
    QQC2.BusyIndicator {
        visible: status.folder.loading && !status.tab.isHome
        running: visible
        implicitWidth: Kirigami.Units.iconSizes.small
        implicitHeight: implicitWidth
        padding: 0
    }
    Item { Layout.fillWidth: true }

    // details | large icons
    Row {
        Layout.rightMargin: Kirigami.Units.largeSpacing
        spacing: 2
        Repeater {
            model: [
                { mode: "details", icon: "view-list-details", text: i18n("Details") },
                { mode: "icons", icon: "view-list-icons", text: i18n("Large icons") }
            ]
            delegate: QQC2.AbstractButton {
                id: b
                required property var modelData
                readonly property bool on: Files.viewMode === modelData.mode
                width: Kirigami.Units.gridUnit * 1.4
                height: width
                hoverEnabled: true
                Accessible.name: modelData.text
                QQC2.ToolTip.text: modelData.text
                QQC2.ToolTip.visible: hovered
                QQC2.ToolTip.delay: Kirigami.Units.toolTipDelay
                onClicked: {
                    Files.viewMode = modelData.mode;
                    if (modelData.mode === "icons" && Files.iconSize < 96) Files.iconSize = 96;
                }
                background: Rectangle {
                    radius: Style.radius - 1
                    color: b.on ? Style.navSelected : b.hovered ? Style.navHover : "transparent"
                }
                contentItem: Kirigami.Icon {
                    source: b.modelData.icon
                    implicitWidth: Kirigami.Units.iconSizes.small
                    implicitHeight: implicitWidth
                }
            }
        }
    }
}
