/*
    Navigation: the pages, and below them how full the system disk is.
    In a narrow window it is a strip with only the symbols, their names
    as tool tips.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import ReBreeze.Storage
import ReBreeze.Ui

ColumnLayout {
    id: side

    property string current: ""
    property bool collapsed: false
    signal pageClicked(string name)

    readonly property int collapsedWidth: Kirigami.Units.smallSpacing * 4 + Kirigami.Units.largeSpacing * 2 + Kirigami.Units.iconSizes.small
    spacing: Kirigami.Units.smallSpacing
    clip: true

    readonly property var pages: [
        { id: "overview", name: i18n("Overview"), icon: "drive-harddisk" },
        { id: "cleanup", name: i18n("Clean up"), icon: "edit-clear-all" },
        { id: "snapshots", name: i18n("Snapshots"), icon: "document-save-all" },
        { id: "automatic", name: i18n("Automatic"), icon: "view-calendar-day" }
    ]

    Repeater {
        model: side.pages
        delegate: NavItem {
            required property var modelData
            objectName: "nav-" + modelData.id
            text: side.collapsed ? "" : modelData.name
            iconName: modelData.icon
            selected: side.current === modelData.id
            onClicked: side.pageClicked(modelData.id)
            Accessible.name: modelData.name
            QQC2.ToolTip.text: modelData.name
            QQC2.ToolTip.visible: side.collapsed && hovered
            QQC2.ToolTip.delay: Kirigami.Units.toolTipDelay
        }
    }

    Item { Layout.fillHeight: true }

    // the system disk at a glance
    ColumnLayout {
        objectName: "sideUsage"
        visible: !side.collapsed && Storage.systemTotal > 0
        spacing: Kirigami.Units.smallSpacing
        Layout.fillWidth: true
        Layout.leftMargin: Kirigami.Units.largeSpacing * 1.5
        Layout.rightMargin: Kirigami.Units.largeSpacing * 1.5
        Layout.bottomMargin: Kirigami.Units.largeSpacing
        QQC2.Label {
            text: i18n("%1 free", Storage.formatSize(Storage.systemTotal - Storage.systemUsed))
            font: Kirigami.Theme.smallFont
            color: Storage.spaceLevel > 0 ? Style.negative : Style.subText
            Layout.fillWidth: true
            elide: Text.ElideRight
        }
        UsageBar {
            value: Storage.systemTotal > 0 ? Storage.systemUsed / Storage.systemTotal : 0
            warnAt: 0.9
        }
    }
}
