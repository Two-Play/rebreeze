/*
    Search results from KRunner: a list grouped by kind (Applications,
    System Settings, Files …) on the left, and a details card for the current
    result on the right with its actions (open, pin, open containing folder,
    jump list entries …). The first result is current, so Enter starts it.
    SPDX-License-Identifier: LGPL-2.1-or-later
*/
import QtQuick
import QtQuick.Layouts

import org.kde.kirigami as Kirigami
import org.kde.plasma.components as PlasmaComponents3

Item {
    id: search

    readonly property var matches: root.runnerModel.count > 0 ? root.runnerModel.modelForRow(0) : null
    readonly property Item current: list.currentItem

    function move(step) {
        if (list.count === 0)
            return;
        list.currentIndex = Math.max(0, Math.min(list.count - 1, list.currentIndex + step));
        list.positionViewAtIndex(list.currentIndex, ListView.Contain);
    }
    // Enter while the runners are still searching waits for them: the best
    // match of the previous text must not be started
    property bool triggerWhenDone: false
    function triggerCurrent() {
        if (root.runnerModel.querying) {
            triggerWhenDone = true;
            return;
        }
        if (matches && list.currentIndex >= 0 && matches.trigger(list.currentIndex, "", null))
            menu.launched();
    }
    function trigger(actionId, argument) {
        if (matches && list.currentIndex >= 0 && matches.trigger(list.currentIndex, actionId, argument))
            menu.launched();
    }
    function openCurrentMenu() {
        if (current)
            showMenu(current, current, current.width / 2, current.height / 2);
    }
    function showMenu(entry, item, x, y) {
        menu.showContextMenu(item, x, y, menu.pinEntries(entry.favoriteId), entry.actionList, matches, entry.index);
    }

    // new results: the best match becomes current again
    Connections {
        target: search.matches
        ignoreUnknownSignals: true
        function onModelReset() { list.currentIndex = 0; }
        function onCountChanged() { if (list.currentIndex < 0 || list.currentIndex >= list.count) list.currentIndex = 0; }
    }
    Connections {
        target: root.runnerModel
        function onQueryChanged() {
            list.currentIndex = 0;
            list.positionViewAtBeginning();
            if (root.runnerModel.query === "") search.triggerWhenDone = false;
        }
        function onQueryingChanged() {
            if (!root.runnerModel.querying && search.triggerWhenDone) {
                search.triggerWhenDone = false;
                search.triggerCurrent();
            }
        }
    }

    RowLayout {
        anchors.fill: parent
        anchors.leftMargin: menu.pad
        anchors.rightMargin: menu.pad + Kirigami.Units.largeSpacing
        anchors.bottomMargin: Kirigami.Units.largeSpacing * 1.5
        spacing: Kirigami.Units.largeSpacing * 1.5

        // ── results ──────────────────────────────────────────────────────
        ListView {
            id: list
            Layout.fillWidth: true
            Layout.fillHeight: true
            Layout.preferredWidth: 1.25
            leftMargin: Kirigami.Units.smallSpacing
            clip: true
            model: search.matches
            currentIndex: 0
            keyNavigationEnabled: false
            highlightFollowsCurrentItem: false
            boundsBehavior: Flickable.StopAtBounds
            Accessible.role: Accessible.List
            Accessible.name: i18n("Search results")

            PlasmaComponents3.ScrollBar.vertical: PlasmaComponents3.ScrollBar {}

            section.property: "group"
            section.criteria: ViewSection.FullString
            section.delegate: PlasmaComponents3.Label {
                required property string section
                width: ListView.view.width
                topPadding: Kirigami.Units.largeSpacing
                bottomPadding: Kirigami.Units.smallSpacing
                leftPadding: Kirigami.Units.largeSpacing
                text: section
                font.weight: Font.DemiBold
                elide: Text.ElideRight
                Accessible.role: Accessible.Heading
            }

            delegate: ItemRow {
                id: result
                required property int index
                required property var model
                readonly property string favoriteId: model.favoriteId || ""
                readonly property var actionList: model.actionList || []
                readonly property string group: model.group || ""
                readonly property string description: model.description || ""
                width: ListView.view.width - ListView.view.leftMargin
                title: model.display || ""
                subtitle: description
                iconSource: model.decoration
                current: ListView.isCurrentItem
                onActivated: {
                    list.currentIndex = index;
                    search.triggerCurrent();
                }
                onContextMenuRequested: (x, y) => {
                    list.currentIndex = index;
                    search.showMenu(result, result, x, y);
                }
            }

            PlasmaComponents3.Label {
                anchors.centerIn: parent
                width: parent.width - Kirigami.Units.gridUnit * 2
                visible: list.count === 0 && !root.runnerModel.querying
                horizontalAlignment: Text.AlignHCenter
                wrapMode: Text.Wrap
                opacity: 0.65
                text: i18n("No results for “%1”", root.runnerModel.query)
            }
            PlasmaComponents3.BusyIndicator {
                anchors.centerIn: parent
                visible: list.count === 0 && root.runnerModel.querying
                running: visible
            }
        }

        // ── details of the current result ─────────────────────────────────
        Rectangle {
            id: card
            Layout.fillHeight: true
            Layout.fillWidth: true
            Layout.preferredWidth: 1
            Layout.topMargin: Kirigami.Units.largeSpacing
            visible: search.current !== null
            radius: Kirigami.Units.cornerRadius + 4
            color: Qt.alpha(Kirigami.Theme.textColor, root.darkTheme ? 0.04 : 0.03)
            border.width: 1
            border.color: root.hairline

            ColumnLayout {
                anchors.fill: parent
                anchors.margins: Kirigami.Units.largeSpacing * 2
                spacing: Kirigami.Units.smallSpacing

                Kirigami.Icon {
                    Layout.alignment: Qt.AlignHCenter
                    Layout.topMargin: Kirigami.Units.largeSpacing
                    Layout.preferredWidth: Kirigami.Units.iconSizes.huge
                    Layout.preferredHeight: Kirigami.Units.iconSizes.huge
                    source: search.current ? search.current.iconSource : ""
                    animated: false
                }
                PlasmaComponents3.Label {
                    Layout.fillWidth: true
                    Layout.topMargin: Kirigami.Units.largeSpacing
                    horizontalAlignment: Text.AlignHCenter
                    text: search.current ? search.current.title : ""
                    font.pointSize: Kirigami.Theme.defaultFont.pointSize * 1.25
                    font.weight: Font.DemiBold
                    wrapMode: Text.Wrap
                    maximumLineCount: 2
                    elide: Text.ElideRight
                    textFormat: Text.PlainText
                }
                PlasmaComponents3.Label {
                    Layout.fillWidth: true
                    horizontalAlignment: Text.AlignHCenter
                    text: search.current ? search.current.group : ""
                    textFormat: Text.PlainText
                    opacity: 0.65
                    font: Kirigami.Theme.smallFont
                    elide: Text.ElideRight
                }
                PlasmaComponents3.Label {
                    Layout.fillWidth: true
                    visible: text !== ""
                    horizontalAlignment: Text.AlignHCenter
                    text: search.current ? search.current.description : ""
                    opacity: 0.8
                    font: Kirigami.Theme.smallFont
                    wrapMode: Text.WrapAtWordBoundaryOrAnywhere
                    maximumLineCount: 3
                    elide: Text.ElideRight
                    textFormat: Text.PlainText
                }

                Rectangle {
                    Layout.fillWidth: true
                    Layout.topMargin: Kirigami.Units.largeSpacing
                    Layout.bottomMargin: Kirigami.Units.smallSpacing
                    height: 1
                    color: root.hairline
                }

                // Open, pin, then the result's own actions
                Repeater {
                    model: {
                        const c = search.current;
                        void root.pinnedModel.favorites;   // re-evaluate after pin/unpin
                        if (!c)
                            return [];
                        const rows = [{ text: i18n("Open"), icon: "document-open-symbolic", run: () => search.triggerCurrent() }];
                        menu.pinEntries(c.favoriteId).forEach(e => rows.push(e));
                        (c.actionList || []).forEach(a => {
                            if (a && a.type !== "separator" && a.type !== "title" && a.text)
                                rows.push({ text: a.text, icon: a.icon || "", run: () => search.trigger(a.actionId, a.actionArgument) });
                        });
                        return rows.slice(0, 8);
                    }
                    ItemRow {
                        required property var modelData
                        Layout.fillWidth: true
                        iconSize: Kirigami.Units.iconSizes.small
                        title: modelData.text
                        iconSource: modelData.icon
                        onActivated: modelData.run()
                    }
                }
                Item { Layout.fillHeight: true }
            }
        }
    }
}
