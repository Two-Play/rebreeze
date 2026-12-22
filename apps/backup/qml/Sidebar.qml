/*
    Navigation: overview, restore, system snapshots; the setup at the
    bottom, and above it the state of the last backup at a glance. In a
    narrow window it is a strip with only the symbols.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import ReBreeze.Backup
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
        { id: "overview", name: i18n("Overview"), icon: "backup" },
        { id: "restore", name: i18n("Restore"), icon: "document-revert" },
        { id: "snapshots", name: i18n("System snapshots"), icon: "camera-photo" }
    ]

    component Entry: NavItem {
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

    Repeater {
        model: side.pages
        delegate: Entry {
            // a backup runs, or the disk is filling up: a dot
            Rectangle {
                readonly property bool busy: modelData.id === "overview" ? Backups.running
                                           : modelData.id === "snapshots" ? Snapper.diskLow : false
                visible: busy && !side.collapsed
                width: Kirigami.Units.smallSpacing * 2
                height: width
                radius: width / 2
                color: modelData.id === "snapshots" ? Style.negative : Style.accent
            }
        }
    }

    Item { Layout.fillHeight: true }

    // the last backup at a glance
    ColumnLayout {
        objectName: "lastBackup"
        visible: !side.collapsed && Settings.configured
        spacing: 0
        Layout.fillWidth: true
        Layout.leftMargin: Kirigami.Units.largeSpacing * 1.5
        Layout.rightMargin: Kirigami.Units.largeSpacing
        Layout.bottomMargin: Kirigami.Units.smallSpacing
        QQC2.Label {
            text: Backups.running ? i18n("Backing up…") : i18n("Last backup")
            color: Style.subText
            font: Kirigami.Theme.smallFont
            Layout.fillWidth: true
            elide: Text.ElideRight
        }
        QQC2.Label {
            objectName: "lastBackupText"
            text: Backups.running ? Math.round(Backups.progress * 100) + " %"
                : Format.valid(Backups.lastSuccess) ? (Format.tick, Format.relative(Backups.lastSuccess))
                : i18n("None yet")
            color: Backups.lastError !== "" && !Backups.running ? Style.negative : Style.text
            font.weight: Font.DemiBold
            Layout.fillWidth: true
            elide: Text.ElideRight
        }
    }

    Entry {
        modelData: ({ id: "setup", name: i18n("Setup"), icon: "configure" })
    }
    Item { implicitHeight: Kirigami.Units.smallSpacing }
}
