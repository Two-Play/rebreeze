/*
    Search results over all modules.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import ReBreeze.Settings

QQC2.ScrollView {
    id: page

    property string query
    signal moduleClicked(string id)
    readonly property var results: Catalog.search(query)
    contentWidth: availableWidth
    // fixed implicit size: the page is sized by the window, this breaks the
    // implicitWidth ↔ availableWidth loop of ScrollView
    implicitWidth: Kirigami.Units.gridUnit * 20
    implicitHeight: Kirigami.Units.gridUnit * 20

    ColumnLayout {
        width: Math.min(page.availableWidth - Kirigami.Units.gridUnit * 3, Kirigami.Units.gridUnit * 48)
        x: Kirigami.Units.gridUnit * 1.5
        spacing: 4

        Item { implicitHeight: Kirigami.Units.gridUnit * 1.2 }
        Kirigami.Heading {
            text: i18n("Results for “%1”", page.query)
            level: 1
            font.pointSize: Kirigami.Theme.defaultFont.pointSize * 1.9
            font.weight: Font.DemiBold
            elide: Text.ElideRight
            Layout.fillWidth: true
            Layout.bottomMargin: Kirigami.Units.largeSpacing
        }
        QQC2.Label {
            visible: page.results.length === 0
            text: i18n("No setting matches this search.")
            color: Style.subText
        }
        Repeater {
            model: page.results
            delegate: SettingCard {
                required property var modelData
                iconName: modelData.icon
                maskIcon: false
                title: modelData.name
                subtitle: (Catalog.category(modelData.category).name || "") + (modelData.description ? " · " + modelData.description : "")
                onClicked: page.moduleClicked(modelData.id)
            }
        }
    }
}
