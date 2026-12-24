/*
    One area of the navigation: its entries (own pages and KDE modules)
    as cards, grouped into sections. An optional header goes on top.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import ReBreeze.Settings
import ReBreeze.Ui

QQC2.ScrollView {
    id: page

    property string areaId
    // entries already shown in the header
    property var skip: []
    property Component header: null
    signal moduleClicked(string id)

    readonly property var info: Nav.area(areaId)
    contentWidth: availableWidth
    // fixed implicit size: the page is sized by the window, this breaks the
    // implicitWidth ↔ availableWidth loop of ScrollView
    implicitWidth: Kirigami.Units.gridUnit * 20
    implicitHeight: Kirigami.Units.gridUnit * 20

    // the title stays at the top once it has scrolled away
    PinnedHeader {
        objectName: "pinnedHeader"
        view: page
        leftMargin: pageColumn.x
        contentWidth: pageColumn.width
        shown: page.contentItem.contentY > titleRow.y + titleRow.height - Kirigami.Units.largeSpacing
        BackButton {}
        Kirigami.Heading {
            text: page.info.name
            level: 2
            font.pointSize: Kirigami.Theme.defaultFont.pointSize * 1.25
            font.weight: Font.DemiBold
            elide: Text.ElideRight
            Layout.fillWidth: true
            Accessible.ignored: true
        }
    }

    ColumnLayout {
        id: pageColumn
        width: Math.min(page.availableWidth - Kirigami.Units.gridUnit * 3, Kirigami.Units.gridUnit * 48)
        x: Kirigami.Units.gridUnit * 1.5
        spacing: Kirigami.Units.smallSpacing

        Item { implicitHeight: Kirigami.Units.gridUnit * 1.2 }
        RowLayout {
            id: titleRow
            spacing: Kirigami.Units.smallSpacing * 2
            Layout.bottomMargin: Kirigami.Units.largeSpacing
            BackButton {}
            Kirigami.Heading {
                text: page.info.name
                level: 1
                font.pointSize: Style.titleSize
                font.weight: Font.DemiBold
            }
        }
        Loader {
            id: headerLoader
            sourceComponent: page.header
            active: page.header !== null
            Layout.fillWidth: true
            Layout.preferredHeight: item ? item.implicitHeight : 0
            onLoaded: item.width = Qt.binding(() => headerLoader.width)
        }

        Repeater {
            model: Nav.sections(page.areaId)
            delegate: ColumnLayout {
                id: section
                required property var modelData
                required property int index
                readonly property var entries: modelData.entries.filter(e => page.skip.indexOf(e.id) === -1)
                visible: entries.length > 0
                spacing: 4
                Layout.fillWidth: true

                QQC2.Label {
                    textFormat: Text.PlainText
                    text: section.modelData.name
                    visible: text !== ""
                    font.weight: Font.DemiBold
                    color: Style.text
                    Layout.topMargin: section.index === 0 && !page.header ? 0 : Kirigami.Units.gridUnit
                    Layout.bottomMargin: Kirigami.Units.smallSpacing
                }
                Repeater {
                    model: section.entries
                    delegate: SettingCard {
                        required property var modelData
                        iconName: modelData.icon
                        title: modelData.title
                        subtitle: modelData.description
                        onClicked: page.moduleClicked(modelData.id)
                    }
                }
            }
        }
        Item { implicitHeight: Kirigami.Units.gridUnit * 2 }
    }
}
