/*
    Search results over all modules.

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

    property string query
    // what Enter opens
    function openFirst() {
        if (results.length > 0) moduleClicked(results[0].open || results[0].id);
    }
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
            const text = (e.title + " " + e.description + " " + (Nav.keywords[id] || "")).toLowerCase();
            if (words.every(w => text.indexOf(w) >= 0)) {
                seen[id] = true;
                out.push(e);
            }
        }
        // the keywords of the KDE modules lead to the own pages too
        for (const m of Catalog.search(query)) {
            const e = Nav.entry(m.id);
            if (!e || seen[e.id]) continue;
            seen[e.id] = true;
            // the module id goes on: "kcm_touchpad" opens the mouse page on its touchpad
            out.push(Object.assign({}, e, { open: m.id }));
        }
        return out.filter(e => e !== null);
    }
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
        shown: page.contentItem.contentY > resultsTitle.y + resultsTitle.height - Kirigami.Units.largeSpacing
        Kirigami.Heading {
            text: resultsTitle.text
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
        spacing: 4

        Item { implicitHeight: Kirigami.Units.gridUnit * 1.2 }
        Kirigami.Heading {
            id: resultsTitle
            text: i18n("Results for “%1”", page.query)
            level: 1
            font.pointSize: Style.titleSize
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
                onClicked: page.moduleClicked(modelData.open || modelData.id)
            }
        }
    }
}
