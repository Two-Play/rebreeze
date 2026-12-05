/*
    All KDE modules of one category as cards, grouped by subcategory.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import ReBreeze.Settings

QQC2.ScrollView {
    id: page

    property string categoryId
    // modules that are already shown elsewhere on the page (own pages)
    property var skip: []
    property bool showTitle: true
    property Component header: null
    signal moduleClicked(string id)

    readonly property var info: Catalog.category(categoryId)
    contentWidth: availableWidth
    // fixed implicit size: the page is sized by the window, this breaks the
    // implicitWidth ↔ availableWidth loop of ScrollView
    implicitWidth: Kirigami.Units.gridUnit * 20
    implicitHeight: Kirigami.Units.gridUnit * 20

    ColumnLayout {
        width: Math.min(page.availableWidth - Kirigami.Units.gridUnit * 3, Kirigami.Units.gridUnit * 48)
        x: Kirigami.Units.gridUnit * 1.5
        spacing: Kirigami.Units.smallSpacing

        Item { implicitHeight: Kirigami.Units.gridUnit * 1.2 }
        Kirigami.Heading {
            visible: page.showTitle
            text: page.info.name || ""
            level: 1
            font.pointSize: Kirigami.Theme.defaultFont.pointSize * 1.9
            font.weight: Font.DemiBold
            Layout.bottomMargin: Kirigami.Units.largeSpacing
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
            model: Catalog.sections(page.categoryId)
            delegate: ColumnLayout {
                id: section
                required property var modelData
                readonly property var modules: modelData.modules.filter(m => page.skip.indexOf(m.id) === -1)
                visible: modules.length > 0
                spacing: 4
                Layout.fillWidth: true

                QQC2.Label {
                    text: section.modelData.name
                    visible: text !== ""
                    font.weight: Font.DemiBold
                    color: Style.text
                    Layout.topMargin: Kirigami.Units.gridUnit
                    Layout.bottomMargin: Kirigami.Units.smallSpacing
                }
                Repeater {
                    model: section.modules
                    delegate: SettingCard {
                        required property var modelData
                        iconName: modelData.icon
                        maskIcon: false
                        title: modelData.name
                        subtitle: modelData.description
                        onClicked: page.moduleClicked(modelData.id)
                    }
                }
            }
        }
        Item { implicitHeight: Kirigami.Units.gridUnit * 2 }
    }
}
