/*
    Start page: one app in a large banner, well-known apps, the categories
    and what was released recently.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import ReBreeze.Ui
import ReBreeze.Store

ScrollPage {
    id: page

    signal openApp(string id)
    signal openCategory(string id)

    maximumWidth: Kirigami.Units.gridUnit * 66
    readonly property int columns: Math.max(1, Math.floor((columnWidth + Kirigami.Units.largeSpacing) / (Kirigami.Units.gridUnit * 15)))
    readonly property var featured: Store.featured()
    // the banner: a well-known app with pictures, another one every day
    readonly property var hero: {
        const withShots = featured.map(id => Store.app(id)).filter(a => a.screenshots && a.screenshots.length > 0);
        if (withShots.length === 0) return null;
        return withShots[Math.floor(Date.now() / 86400000) % withShots.length];
    }

    PageTitle {
        title: i18n("Home")
        subtitle: i18n("Apps for this computer from Flathub and the system's own sources")
    }

    // ---- banner ----------------------------------------------------------
    Rectangle {
        id: banner
        visible: page.hero !== null
        objectName: "hero"
        Layout.fillWidth: true
        implicitHeight: Kirigami.Units.gridUnit * 13
        radius: Style.radiusLarge
        clip: true
        gradient: Gradient {
            orientation: Gradient.Horizontal
            GradientStop { position: 0; color: Qt.tint(Style.content, Style.alpha(Style.accent, 0.35)) }
            GradientStop { position: 1; color: Qt.tint(Style.content, Style.alpha(Style.accent, 0.08)) }
        }
        border.color: Style.cardBorder

        // a picture of the app, leaning in from the right
        Image {
            id: shot
            source: page.hero ? page.hero.screenshots[0] : ""
            asynchronous: true
            fillMode: Image.PreserveAspectCrop
            width: parent.width * 0.5
            height: parent.height * 0.82
            anchors.right: parent.right
            anchors.rightMargin: -Kirigami.Units.gridUnit
            anchors.bottom: parent.bottom
            anchors.bottomMargin: -Kirigami.Units.gridUnit * 0.6
            opacity: status === Image.Ready ? 1 : 0
            Behavior on opacity { NumberAnimation { duration: Style.animDuration * 2 } }
            layer.enabled: true
        }
        ColumnLayout {
            anchors.left: parent.left
            anchors.leftMargin: Kirigami.Units.gridUnit * 1.6
            anchors.verticalCenter: parent.verticalCenter
            width: parent.width * 0.45
            spacing: Kirigami.Units.smallSpacing * 2
            QQC2.Label {
                text: i18n("Featured")
                color: Style.accent
                font.weight: Font.DemiBold
                font.pointSize: Kirigami.Theme.smallFont.pointSize
            }
            RowLayout {
                spacing: Kirigami.Units.largeSpacing
                Kirigami.Icon {
                    source: page.hero ? page.hero.icon : ""
                    Layout.preferredWidth: Kirigami.Units.iconSizes.large
                    Layout.preferredHeight: Kirigami.Units.iconSizes.large
                }
                QQC2.Label {
                    text: page.hero ? page.hero.name : ""
                    font.pointSize: Style.titleSize
                    font.weight: Font.DemiBold
                    elide: Text.ElideRight
                    Layout.fillWidth: true
                }
            }
            QQC2.Label {
                text: page.hero ? page.hero.summary : ""
                wrapMode: Text.Wrap
                maximumLineCount: 3
                elide: Text.ElideRight
                Layout.fillWidth: true
            }
            AccentButton {
                text: i18n("Show")
                Layout.topMargin: Kirigami.Units.smallSpacing
                onClicked: page.openApp(page.hero.id)
            }
        }
    }

    // ---- well-known apps -------------------------------------------------
    SectionLabel { text: i18n("Popular apps") }
    GridLayout {
        columns: page.columns
        columnSpacing: Kirigami.Units.largeSpacing
        rowSpacing: Kirigami.Units.largeSpacing
        Layout.fillWidth: true
        Repeater {
            model: AppModel { objectName: "featuredModel"; ids: page.featured }
            delegate: AppCard {
                required property var model
                appId: model.appId
                name: model.name
                summary: model.summary
                iconSource: model.iconSource
                sources: model.sources
                installed: model.installed
                busy: model.busy
                progress: model.progress
                Layout.fillWidth: true
                Layout.preferredWidth: 1
                onClicked: page.openApp(appId)
            }
        }
    }

    // ---- categories ------------------------------------------------------
    SectionLabel { text: i18n("Categories") }
    GridLayout {
        columns: Math.max(2, page.columns + 1)
        columnSpacing: Kirigami.Units.largeSpacing
        rowSpacing: Kirigami.Units.largeSpacing
        Layout.fillWidth: true
        Repeater {
            model: Store.categories()
            delegate: Tile {
                required property var modelData
                name: modelData.name
                iconName: modelData.icon
                maskIcon: true
                Layout.fillWidth: true
                Layout.preferredWidth: 1
                onClicked: page.openCategory(modelData.id)
            }
        }
    }
    QQC2.Button {
        objectName: "showAll"
        text: i18n("Show all %1 apps", Store.appCount.toLocaleString(Qt.locale(), "f", 0))
        icon.name: "view-app-grid"
        flat: true
        Layout.alignment: Qt.AlignRight
        onClicked: page.openCategory("all")
    }

    // ---- recently released -----------------------------------------------
    SectionLabel { text: i18n("New and updated") }
    GridLayout {
        columns: page.columns
        columnSpacing: Kirigami.Units.largeSpacing
        rowSpacing: Kirigami.Units.largeSpacing
        Layout.fillWidth: true
        Repeater {
            model: AppModel { sort: "recent"; limit: page.columns * 3 }
            delegate: AppCard {
                required property var model
                appId: model.appId
                name: model.name
                summary: model.summary
                iconSource: model.iconSource
                sources: model.sources
                installed: model.installed
                busy: model.busy
                progress: model.progress
                Layout.fillWidth: true
                Layout.preferredWidth: 1
                onClicked: page.openApp(appId)
            }
        }
    }
    Item { implicitHeight: Kirigami.Units.gridUnit * 2 }
}
