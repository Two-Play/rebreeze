/*
    Navigation: the library pages, the play queue and the settings, like
    the Windows 11 media player. Collapsed it is a narrow strip of symbols.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import ReBreeze.MediaPlayer
import ReBreeze.Ui

ColumnLayout {
    id: side

    property string current: ""
    property bool collapsed: false
    property int queueCount: 0
    signal pageClicked(string name)

    readonly property int collapsedWidth: Kirigami.Units.smallSpacing * 4 + Kirigami.Units.largeSpacing * 2 + Kirigami.Units.iconSizes.small
    spacing: Kirigami.Units.smallSpacing
    clip: true

    readonly property var pages: [
        { id: "home", name: i18n("Home"), icon: "go-home" },
        { id: "music", name: i18n("Music library"), icon: "folder-music" },
        { id: "videos", name: i18n("Video library"), icon: "folder-videos" },
        { id: "queue", name: i18n("Play queue"), icon: "view-media-playlist" }
    ]

    component Entry: NavItem {
        id: entry
        property string pageId
        property string name
        objectName: "nav-" + pageId
        text: side.collapsed ? "" : name
        selected: side.current === pageId
        onClicked: side.pageClicked(pageId)
        Accessible.name: name
        QQC2.ToolTip.text: name
        QQC2.ToolTip.visible: side.collapsed && hovered
        QQC2.ToolTip.delay: Kirigami.Units.toolTipDelay
    }

    Item { implicitHeight: Kirigami.Units.smallSpacing }
    Repeater {
        model: side.pages
        delegate: Entry {
            required property var modelData
            pageId: modelData.id
            name: modelData.name
            iconName: modelData.icon
            QQC2.Label {
                visible: modelData.id === "queue" && side.queueCount > 0 && !side.collapsed
                text: side.queueCount
                color: Style.subText
                font: Kirigami.Theme.smallFont
            }
        }
    }

    Item { Layout.fillHeight: true }

    Entry {
        pageId: "settings"
        name: i18n("Settings")
        iconName: "configure"
    }
    Item { implicitHeight: Kirigami.Units.smallSpacing }
}
