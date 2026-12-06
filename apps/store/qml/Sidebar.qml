/*
    Navigation: the store with its search, the pages, the categories and
    at the bottom what is being installed or updated right now.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import ReBreeze.Ui
import ReBreeze.Store

ColumnLayout {
    id: side

    // "home", "installed", "updates" or "cat:<id>"
    property string current: ""
    property alias searchField: search
    signal navigate(string id)
    signal searchChanged(string text)

    spacing: Kirigami.Units.smallSpacing

    SidebarHeader {
        title: i18n("Store")
        subtitle: Store.loading ? i18n("Reading the catalogue…") : i18np("%1 app", "%1 apps", Store.appCount)
        iconName: "plasmadiscover"
    }

    SearchField {
        id: search
        objectName: "search"
        placeholderText: i18n("Search apps")
        enabled: !Store.loading
        Layout.fillWidth: true
        Layout.leftMargin: Kirigami.Units.largeSpacing
        Layout.rightMargin: Kirigami.Units.largeSpacing
        Layout.bottomMargin: Kirigami.Units.largeSpacing
        onTextChanged: side.searchChanged(text)
    }

    NavItem {
        text: i18n("Home")
        iconName: "go-home"
        selected: side.current === "home"
        onClicked: side.navigate("home")
    }
    NavItem {
        text: i18n("Installed")
        iconName: "view-list-details"
        selected: side.current === "installed"
        onClicked: side.navigate("installed")
    }
    NavItem {
        objectName: "nav-updates"
        text: i18n("Updates")
        iconName: "update-none"
        selected: side.current === "updates"
        onClicked: side.navigate("updates")
        // how many are waiting
        Rectangle {
            visible: Store.updates.length > 0
            implicitWidth: Math.max(height, badge.implicitWidth + Kirigami.Units.smallSpacing * 2)
            implicitHeight: badge.implicitHeight + 2
            radius: height / 2
            color: Style.accent
            QQC2.Label {
                id: badge
                anchors.centerIn: parent
                text: Store.updates.length
                color: Kirigami.Theme.highlightedTextColor
                font: Kirigami.Theme.smallFont
            }
        }
    }

    QQC2.Label {
        text: i18n("Categories")
        color: Style.subText
        font: Kirigami.Theme.smallFont
        Layout.leftMargin: Kirigami.Units.largeSpacing * 1.5
        Layout.topMargin: Kirigami.Units.largeSpacing
    }
    // the categories scroll when the window is low
    QQC2.ScrollView {
        Layout.fillWidth: true
        Layout.fillHeight: true
        contentWidth: availableWidth
        QQC2.ScrollBar.horizontal.policy: QQC2.ScrollBar.AlwaysOff
        ColumnLayout {
            width: parent.width
            spacing: Kirigami.Units.smallSpacing
            Repeater {
                model: Store.categories()
                delegate: NavItem {
                    required property var modelData
                    text: modelData.name
                    iconName: modelData.icon
                    maskIcon: false
                    selected: side.current === "cat:" + modelData.id
                    onClicked: side.navigate("cat:" + modelData.id)
                }
            }
        }
    }

    // ---- what is being done --------------------------------------------
    Repeater {
        model: Store.jobs
        delegate: ColumnLayout {
            id: job
            required property var modelData
            spacing: 3
            Layout.fillWidth: true
            Layout.leftMargin: Kirigami.Units.largeSpacing
            Layout.rightMargin: Kirigami.Units.largeSpacing
            RowLayout {
                spacing: Kirigami.Units.smallSpacing * 2
                Kirigami.Icon {
                    source: job.modelData.icon
                    Layout.preferredWidth: Kirigami.Units.iconSizes.small
                    Layout.preferredHeight: Kirigami.Units.iconSizes.small
                }
                QQC2.Label {
                    text: job.modelData.title
                    elide: Text.ElideRight
                    font: Kirigami.Theme.smallFont
                    Layout.fillWidth: true
                }
                QQC2.Label {
                    visible: job.modelData.progress >= 0
                    text: i18nc("percent", "%1 %", job.modelData.progress)
                    color: Style.subText
                    font.pointSize: Kirigami.Theme.smallFont.pointSize
                    font.features: { "tnum": 1 }
                }
            }
            UsageBar {
                value: job.modelData.progress >= 0 ? job.modelData.progress / 100 : 0
                warnAt: 2
                visible: job.modelData.running
                duration: Style.animDuration
            }
            QQC2.Label {
                text: job.modelData.status
                color: Style.subText
                font: Kirigami.Theme.smallFont
                elide: Text.ElideRight
                Layout.fillWidth: true
            }
        }
    }
    Item { implicitHeight: Kirigami.Units.largeSpacing }
}
