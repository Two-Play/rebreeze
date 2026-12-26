/*
    Navigation of the gallery: the app badge, a search over every building
    block, one entry per page and at the bottom the colour scheme the
    gallery is shown in (only this window: nothing is saved).

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import ReBreeze.Gallery
import ReBreeze.Ui

ColumnLayout {
    id: side

    property var pages: []
    property var catalog: []
    property string current
    signal pageClicked(string id)
    signal sampleClicked(string page, string name)

    readonly property string query: search.text.trim().toLowerCase()
    readonly property var hits: query === "" ? []
        : catalog.filter(c => c.name.toLowerCase().indexOf(query) >= 0 || c.what.toLowerCase().indexOf(query) >= 0)

    function focusSearch() {
        search.forceActiveFocus();
        search.selectAll();
    }

    spacing: Kirigami.Units.smallSpacing

    SidebarHeader {
        title: i18n("UI Gallery")
        subtitle: i18n("%1 building blocks", side.catalog.length)
        iconName: "applications-development"
    }

    SearchField {
        id: search
        objectName: "search"
        placeholderText: i18n("Find a building block")
        Layout.fillWidth: true
        Layout.leftMargin: Kirigami.Units.smallSpacing * 2
        Layout.rightMargin: Kirigami.Units.smallSpacing * 2
        Layout.bottomMargin: Kirigami.Units.smallSpacing
        Keys.onReturnPressed: if (side.hits.length > 0) side.sampleClicked(side.hits[0].page, side.hits[0].name)
    }

    // ---- the pages (or, while searching, the building blocks found) -------
    QQC2.ScrollView {
        Layout.fillWidth: true
        Layout.fillHeight: true
        contentWidth: availableWidth
        QQC2.ScrollBar.horizontal.policy: QQC2.ScrollBar.AlwaysOff

        ColumnLayout {
            width: parent.width
            spacing: 2

            Repeater {
                model: side.query === "" ? side.pages : []
                delegate: NavItem {
                    required property var modelData
                    objectName: "nav-" + modelData.id
                    text: modelData.name
                    iconName: modelData.icon
                    selected: side.current === modelData.id
                    onClicked: side.pageClicked(modelData.id)
                }
            }

            Repeater {
                model: side.hits
                delegate: NavItem {
                    required property var modelData
                    objectName: "hit-" + modelData.name
                    text: modelData.name
                    iconName: "code-class"
                    onClicked: side.sampleClicked(modelData.page, modelData.name)
                    QQC2.ToolTip.text: modelData.what
                    QQC2.ToolTip.visible: hovered
                    QQC2.ToolTip.delay: Kirigami.Units.toolTipDelay
                }
            }
            QQC2.Label {
                visible: side.query !== "" && side.hits.length === 0
                text: i18n("Nothing found")
                color: Style.subText
                Layout.leftMargin: Kirigami.Units.gridUnit
                Layout.topMargin: Kirigami.Units.smallSpacing
            }
        }
    }

    // ---- colour scheme ----------------------------------------------------
    ColumnLayout {
        spacing: Kirigami.Units.smallSpacing
        Layout.fillWidth: true
        Layout.margins: Kirigami.Units.largeSpacing
        QQC2.Label {
            text: i18n("Show in")
            color: Style.subText
            font: Kirigami.Theme.smallFont
        }
        QQC2.ComboBox {
            id: schemeBox
            objectName: "schemeBox"
            Layout.fillWidth: true
            model: [{ id: "", name: i18n("The system's colours") }].concat(Gallery.schemes)
            textRole: "name"
            valueRole: "id"
            currentIndex: Math.max(0, model.findIndex(s => s.id === Gallery.scheme))
            onActivated: index => Gallery.scheme = model[index].id
            Accessible.name: i18n("Colour scheme of the gallery")
        }
    }
}
