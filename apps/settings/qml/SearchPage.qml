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
    // own pages first (by title or description), then the KDE modules;
    // a module that has an own page shows as that page
    readonly property var results: {
        const words = query.toLowerCase().split(/\s+/).filter(w => w !== "");
        if (words.length === 0) return [];
        const seen = {};
        const out = [];
        for (const id in Nav.own) {
            const e = Nav.entry(id);
            const text = (e.title + " " + e.description).toLowerCase();
            if (words.every(w => text.indexOf(w) >= 0)) {
                seen[id] = true;
                out.push(e);
            }
        }
        for (const m of Catalog.search(query)) {
            const id = Nav.replaced[m.id] || m.id;
            if (seen[id]) continue;
            seen[id] = true;
            out.push(Nav.entry(id));
        }
        return out.filter(e => e !== null);
    }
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
                title: modelData.title
                subtitle: Nav.area(Nav.areaOf(modelData.id)).name + (modelData.description ? " · " + modelData.description : "")
                onClicked: page.moduleClicked(modelData.id)
            }
        }
    }
}
