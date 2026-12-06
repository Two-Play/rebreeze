/*
    All apps of a category, or what a search found, as a grid of cards.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import ReBreeze.Ui
import ReBreeze.Store

// the grid itself scrolls (one view, so only the visible cards exist)
GridView {
    id: grid
    objectName: "grid"

    property string category
    property string query
    // the category's name, shown as the title
    property string title
    readonly property bool isSearch: query !== ""
    signal openApp(string id)

    readonly property real maxWidth: Kirigami.Units.gridUnit * 66
    readonly property real gridWidth: Math.min(width - Kirigami.Units.gridUnit * 3, maxWidth)
    readonly property int columns: Math.max(1, Math.floor((gridWidth + Kirigami.Units.largeSpacing) / (Kirigami.Units.gridUnit * 15)))

    implicitWidth: Kirigami.Units.gridUnit * 20
    implicitHeight: Kirigami.Units.gridUnit * 20
    clip: true
    QQC2.ScrollBar.vertical: QQC2.ScrollBar {}

    AppModel {
        id: apps
        objectName: "browseModel"
        category: grid.isSearch ? "" : grid.category
        search: grid.query
    }

    // the grid keeps its maximum width in the middle of the page
    leftMargin: Math.max(Kirigami.Units.gridUnit * 1.5, (width - grid.gridWidth) / 2)
    rightMargin: Math.max(0, width - leftMargin - grid.gridWidth)
    model: apps
    cellWidth: Math.floor(grid.gridWidth / grid.columns)
    cellHeight: Kirigami.Units.gridUnit * 5.4 + Kirigami.Units.largeSpacing
    reuseItems: true
    header: ColumnLayout {
        width: grid.gridWidth
        spacing: 0
        Item { implicitHeight: Kirigami.Units.smallSpacing }
        PageTitle {
            title: grid.isSearch ? i18n("Results for “%1”", grid.query) : grid.title
            subtitle: i18np("%1 app", "%1 apps", apps.count)
        }
        // nothing found
        ColumnLayout {
            visible: apps.count === 0
            spacing: Kirigami.Units.largeSpacing
            Layout.fillWidth: true
            Layout.topMargin: Kirigami.Units.gridUnit * 3
            Kirigami.Icon {
                source: "edit-find"
                isMask: true
                color: Style.subText
                Layout.alignment: Qt.AlignHCenter
                Layout.preferredWidth: Kirigami.Units.iconSizes.huge
                Layout.preferredHeight: Kirigami.Units.iconSizes.huge
            }
            QQC2.Label {
                text: i18n("No app found. Try another word.")
                color: Style.subText
                Layout.alignment: Qt.AlignHCenter
            }
        }
    }
    footer: Item { width: 1; height: Kirigami.Units.gridUnit * 2 }
    delegate: Item {
        id: cell
        required property var model
        width: grid.cellWidth
        height: grid.cellHeight
        AppCard {
            x: 0
            width: cell.width - Kirigami.Units.largeSpacing
            height: cell.height - Kirigami.Units.largeSpacing
            appId: cell.model.appId
            name: cell.model.name
            summary: cell.model.summary
            iconSource: cell.model.iconSource
            sources: cell.model.sources
            installed: cell.model.installed
            busy: cell.model.busy
            progress: cell.model.progress
            onClicked: grid.openApp(appId)
        }
    }
}
