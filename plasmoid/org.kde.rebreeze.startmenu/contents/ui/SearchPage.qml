/*
    The search results (SearchEngine.qml): chips to filter by kind on top, the
    list on the left (the best match first, then groups), and on the right
    the selected result large with its actions: open, run as administrator,
    pin to Start and to the task bar, open the location, and whatever the
    result offers itself (jump list entries, copy …).

    Keyboard. The search field keeps the focus, so typing goes on: Up and
    Down choose a result, Enter opens it, Ctrl+Enter opens its location, the
    menu key opens its menu. Tab goes into the actions (Up, Down, Tab; Enter
    runs; Left or Escape lead back), Shift+Tab to the chips (Left, Right).

    Text of results (file names, what plugins answer) is always plain text.
    SPDX-License-Identifier: LGPL-2.1-or-later
*/
import QtQuick
import QtQuick.Layouts

import org.kde.kirigami as Kirigami
import org.kde.plasma.components as PlasmaComponents3

Item {
    id: search

    readonly property var engine: root.search

    // ── the selected result ───────────────────────────────────────────────
    property string currentKey: ""
    readonly property var current: currentKey === "" ? null : engine.entry(currentKey)
    // chosen with Up/Down: the row shows the focus ring
    property bool keyboardNav: false
    property int seenGeneration: -1

    function select(index) {
        list.currentIndex = index;
        currentKey = index >= 0 && index < engine.shown.count ? engine.shown.get(index).key : "";
    }
    function indexOfKey(key) {
        for (let i = 0; i < engine.shown.count; ++i) {
            if (engine.shown.get(i).key === key)
                return i;
        }
        return -1;
    }
    function move(step) {
        if (list.count === 0)
            return;
        keyboardNav = true;
        select(Math.max(0, Math.min(list.count - 1, list.currentIndex + step)));
        list.positionViewAtIndex(list.currentIndex, ListView.Contain);
    }

    Connections {
        target: search.engine
        function onCommitted() {
            // another text or filter: the best match; else the selection stays
            let index = search.indexOfKey(search.currentKey);
            if (search.seenGeneration !== search.engine.generation) {
                search.seenGeneration = search.engine.generation;
                search.keyboardNav = false;
                index = 0;
                list.positionViewAtBeginning();
            }
            search.select(search.engine.shown.count === 0 ? -1 : Math.max(0, index));
            if (search.triggerWhenDone) {
                if (search.engine.shown.count > 0) {
                    search.triggerWhenDone = false;
                    search.triggerCurrent();
                } else if (!search.engine.querying) {
                    search.triggerWhenDone = false;
                }
            }
        }
        function onQueryChanged() {
            if (search.engine.query.trim() === "")
                search.triggerWhenDone = false;
        }
    }

    // ── actions ───────────────────────────────────────────────────────────
    // Enter right after typing waits for the list of that text: the best
    // match of the text before must not be started
    property bool triggerWhenDone: false
    function triggerCurrent() {
        if (!engine.settled || (engine.shown.count === 0 && engine.querying)) {
            triggerWhenDone = true;
            return;
        }
        if (current)
            runAction(current, { id: "open" });
    }
    function hasLocation(e) {
        return e !== null && (e.kind === "apps" || e.kind === "documents") && root.folderOf(e.url) !== "";
    }
    // Ctrl+Enter; false when the result has no place
    function openLocation() {
        if (!engine.settled || !hasLocation(current))
            return false;
        runAction(current, { id: "location" });
        return true;
    }

    // [{id, text, icon, hint}] (and actionId, actionArgument for "model")
    function actionsFor(e) {
        void root.pinnedModel.favorites;    // again after pinning
        void root.taskBars;
        if (!e)
            return [];
        const rows = [{ id: "open", text: e.kind === "calc" ? i18n("Copy result") : i18n("Open"),
                        icon: e.kind === "calc" ? "edit-copy-symbolic" : "document-open-symbolic", hint: i18nc("keyboard key", "Enter") }];
        if (e.kind === "apps") {
            if (root.localPath(e.url).endsWith(".desktop"))
                rows.push({ id: "admin", text: i18n("Run as administrator"), icon: "security-high-symbolic", hint: "" });
            if (root.canPin(e.favoriteId)) {
                rows.push(root.isPinned(e.favoriteId)
                    ? { id: "unpin", text: i18n("Unpin from Start"), icon: "window-unpin", hint: "" }
                    : { id: "pin", text: i18n("Pin to Start"), icon: "pin", hint: "" });
                if (root.taskBars.length > 0)
                    rows.push(root.isOnTaskBar(e.favoriteId)
                        ? { id: "taskunpin", text: i18n("Unpin from task bar"), icon: "window-unpin", hint: "" }
                        : { id: "taskpin", text: i18n("Pin to task bar"), icon: "pin", hint: "" });
            }
        }
        const location = hasLocation(e);
        if (location)
            rows.push({ id: "location", text: e.kind === "apps" ? i18n("Open file location") : i18n("Open location"),
                        icon: "document-open-folder", hint: i18nc("keyboard keys", "Ctrl+Enter") });
        Array.from(e.actions || []).forEach(a => {
            if (!a || a.type === "separator" || a.type === "title" || !a.text)
                return;
            // the plugin's own "open containing folder": there is one already
            if (location && a.icon === "document-open-folder")
                return;
            // "&Open": the text of a menu entry, without its accelerator mark
            rows.push({ id: "model", text: String(a.text).replace(/&(.)/g, "$1"), icon: typeof a.icon === "string" ? a.icon : "", hint: "",
                        actionId: a.actionId, actionArgument: a.actionArgument });
        });
        return rows.slice(0, 9);
    }
    function runAction(e, action) {
        switch (action.id) {
        case "open":
            if (e.source.trigger(e.key, "", null))
                menu.launched();
            break;
        case "model":
            if (e.source.trigger(e.key, action.actionId, action.actionArgument))
                menu.launched();
            break;
        case "admin":
            if (root.runAsAdministrator(root.localPath(e.url)))
                menu.launched();
            break;
        case "pin":
            root.pin(e.favoriteId);
            break;
        case "unpin":
            root.unpin(e.favoriteId);
            break;
        case "taskpin":
            root.pinToTaskBar(e.favoriteId);
            break;
        case "taskunpin":
            root.unpinFromTaskBar(e.favoriteId);
            break;
        case "location":
            root.openUrl(root.folderOf(e.url));
            menu.launched();
            break;
        }
    }
    readonly property var actions: actionsFor(current)

    function openCurrentMenu() {
        if (list.currentItem)
            showMenu(current, list.currentItem, list.currentItem.width / 2, list.currentItem.height / 2);
    }
    function showMenu(e, item, x, y) {
        if (!e)
            return;
        const entries = actionsFor(e).map(a => ({ text: a.text, icon: a.icon, run: () => search.runAction(e, a) }));
        menu.showContextMenu(item, x, y, entries, [], null, -1);
    }

    // ── keyboard focus beyond the search field ────────────────────────────
    function focusActions() {
        const first = actionRows.itemAt(0);
        if (!first)
            return false;
        first.forceActiveFocus(Qt.TabFocusReason);
        return true;
    }
    function focusAction(index) {
        const item = actionRows.itemAt(index);
        if (item)
            item.forceActiveFocus(Qt.TabFocusReason);
    }
    function focusChips() {
        const index = Math.max(0, engine.filters.findIndex(f => f.id === engine.filter));
        chipRows.itemAt(index).forceActiveFocus(Qt.BacktabFocusReason);
    }
    function actionKey(event, index) {
        const step = to => {
            const item = actionRows.itemAt(to);
            if (item)
                item.forceActiveFocus(Qt.TabFocusReason);
            else
                menu.focusSearch();
        };
        switch (event.key) {
        case Qt.Key_Down:
            if (index < actionRows.count - 1)
                step(index + 1);
            break;
        case Qt.Key_Tab:
            step(index + 1);
            break;
        case Qt.Key_Up:
        case Qt.Key_Backtab:
            step(index - 1);
            break;
        case Qt.Key_Left:
        case Qt.Key_Escape:
            menu.focusSearch();
            break;
        default:
            if (!menu.typeToSearch(event))
                return;
        }
        event.accepted = true;
    }
    function chipKey(event, index) {
        const count = engine.filters.length;
        const choose = to => {
            engine.filter = engine.filters[to].id;
            chipRows.itemAt(to).forceActiveFocus(Qt.TabFocusReason);
        };
        switch (event.key) {
        case Qt.Key_Right:
            choose(Math.min(count - 1, index + 1));
            break;
        case Qt.Key_Left:
            choose(Math.max(0, index - 1));
            break;
        case Qt.Key_Tab:
        case Qt.Key_Backtab:
        case Qt.Key_Down:
        case Qt.Key_Escape:
            menu.focusSearch();
            break;
        default:
            if (!menu.typeToSearch(event))
                return;
        }
        event.accepted = true;
    }

    // for tests
    readonly property alias list: list
    readonly property alias actionRows: actionRows
    readonly property alias chipRows: chipRows
    readonly property alias emptyState: emptyState
    readonly property alias busyLine: busyLine
    readonly property alias card: card

    ColumnLayout {
        anchors.fill: parent
        anchors.leftMargin: menu.pad
        anchors.rightMargin: menu.pad + Kirigami.Units.largeSpacing
        anchors.bottomMargin: Kirigami.Units.largeSpacing * 1.5
        spacing: 0

        // ── filter ───────────────────────────────────────────────────────
        Row {
            Layout.leftMargin: Kirigami.Units.largeSpacing - 3
            spacing: Kirigami.Units.smallSpacing
            Accessible.role: Accessible.Grouping
            Accessible.name: i18n("Show")

            Repeater {
                id: chipRows
                model: search.engine.filters
                FilterChip {
                    required property var modelData
                    required property int index
                    text: modelData.text
                    checked: search.engine.filter === modelData.id
                    onClicked: search.engine.filter = modelData.id
                    onKeyPressed: event => search.chipKey(event, index)
                }
            }
        }

        // ── still searching: a quiet line, nothing that moves the list ───
        Item {
            id: busyLine
            // not for the blink of an eye a fast search takes
            property bool shown: false
            Layout.fillWidth: true
            Layout.topMargin: Kirigami.Units.smallSpacing
            Layout.leftMargin: Kirigami.Units.largeSpacing
            implicitHeight: 2
            clip: true
            opacity: shown ? 1 : 0
            Behavior on opacity { NumberAnimation { duration: Kirigami.Units.longDuration } }
            Accessible.role: Accessible.ProgressBar
            Accessible.name: i18n("Searching")
            Accessible.ignored: !shown

            readonly property bool wanted: search.engine.querying && search.visible
            onWantedChanged: if (!wanted) shown = false
            Timer {
                interval: 400
                running: busyLine.wanted && !busyLine.shown
                onTriggered: busyLine.shown = true
            }
            Rectangle {
                width: parent.width * 0.3
                height: parent.height
                radius: 1
                color: root.accent
                XAnimator on x {
                    from: -busyLine.width * 0.3
                    to: busyLine.width
                    duration: 1400
                    loops: Animation.Infinite
                    running: busyLine.shown
                }
            }
        }

        RowLayout {
            Layout.fillWidth: true
            Layout.fillHeight: true
            spacing: Kirigami.Units.largeSpacing * 1.5
            visible: !emptyState.visible

            // ── results ──────────────────────────────────────────────────
            ListView {
                id: list
                Layout.fillWidth: true
                Layout.fillHeight: true
                Layout.preferredWidth: 1.25
                leftMargin: Kirigami.Units.smallSpacing
                clip: true
                model: search.engine.shown
                currentIndex: -1
                keyNavigationEnabled: false
                highlightFollowsCurrentItem: false
                boundsBehavior: Flickable.StopAtBounds
                Accessible.role: Accessible.List
                Accessible.name: i18n("Search results")

                PlasmaComponents3.ScrollBar.vertical: PlasmaComponents3.ScrollBar {}

                section.property: "section"
                section.criteria: ViewSection.FullString
                section.delegate: PlasmaComponents3.Label {
                    required property string section
                    width: ListView.view.width
                    topPadding: Kirigami.Units.largeSpacing
                    bottomPadding: Kirigami.Units.smallSpacing
                    leftPadding: Kirigami.Units.largeSpacing
                    text: search.engine.sectionName(section)
                    textFormat: Text.PlainText
                    font.weight: Font.DemiBold
                    elide: Text.ElideRight
                    Accessible.role: Accessible.Heading
                }

                delegate: ItemRow {
                    id: result
                    required property int index
                    required property string key
                    required property string section
                    readonly property var entry: search.engine.entry(key)
                    width: ListView.view.width - ListView.view.leftMargin
                    title: entry ? entry.title : ""
                    subtitle: entry ? entry.subtitle : ""
                    iconSource: entry ? entry.icon : ""
                    iconSize: section === "best" ? Kirigami.Units.iconSizes.medium : Kirigami.Units.iconSizes.smallMedium
                    current: ListView.isCurrentItem
                    ring: current && search.keyboardNav
                    Accessible.name: title + (subtitle ? ", " + subtitle : "") + ", " + search.engine.sectionName(section)
                    Accessible.selectable: true
                    Accessible.selected: current
                    onActivated: {
                        search.select(index);
                        search.triggerCurrent();
                    }
                    onContextMenuRequested: (x, y) => {
                        search.select(index);
                        search.showMenu(entry, result, x, y);
                    }
                }
            }

            // ── the selected result ──────────────────────────────────────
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
                Accessible.role: Accessible.Pane
                Accessible.name: search.current ? search.current.title : ""

                ColumnLayout {
                    anchors.fill: parent
                    anchors.margins: Kirigami.Units.largeSpacing * 2
                    spacing: Kirigami.Units.smallSpacing

                    Kirigami.Icon {
                        Layout.alignment: Qt.AlignHCenter
                        Layout.topMargin: Kirigami.Units.largeSpacing
                        Layout.preferredWidth: Kirigami.Units.iconSizes.huge
                        Layout.preferredHeight: Kirigami.Units.iconSizes.huge
                        source: search.current ? search.current.icon : ""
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
                        // what the plugin calls it ("Audio", "Folders"), else the group
                        text: search.current ? (search.current.group || search.engine.sectionName(search.current.kind)) : ""
                        textFormat: Text.PlainText
                        opacity: 0.65
                        font: Kirigami.Theme.smallFont
                        elide: Text.ElideRight
                    }
                    PlasmaComponents3.Label {
                        Layout.fillWidth: true
                        visible: text !== ""
                        horizontalAlignment: Text.AlignHCenter
                        text: search.current ? search.current.subtitle : ""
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

                    Repeater {
                        id: actionRows
                        model: search.actions
                        ActionRow {
                            required property var modelData
                            required property int index
                            Layout.fillWidth: true
                            Layout.leftMargin: -3
                            Layout.rightMargin: -3
                            text: modelData.text
                            iconSource: modelData.icon
                            hint: modelData.hint
                            onActivated: {
                                // the action may replace the rows (and this one with them)
                                const page = search, keep = activeFocus, at = index;
                                page.runAction(page.current, modelData);
                                // "Pin" became "Unpin": the focus stays on that row
                                if (keep)
                                    Qt.callLater(page.focusAction, at);
                            }
                            onKeyPressed: event => search.actionKey(event, index)
                        }
                    }
                    Item { Layout.fillHeight: true }
                }
            }
        }

        // ── nothing found ────────────────────────────────────────────────
        Item {
            id: emptyState
            Layout.fillWidth: true
            Layout.fillHeight: true
            visible: search.engine.settled && !search.engine.querying && search.engine.shown.count === 0 && search.engine.query.trim() !== ""

            ColumnLayout {
                anchors.centerIn: parent
                width: parent.width - Kirigami.Units.gridUnit * 4
                spacing: Kirigami.Units.largeSpacing

                Kirigami.Icon {
                    Layout.alignment: Qt.AlignHCenter
                    Layout.preferredWidth: Kirigami.Units.iconSizes.large
                    Layout.preferredHeight: Kirigami.Units.iconSizes.large
                    source: "search-symbolic"
                    isMask: true
                    color: Qt.alpha(Kirigami.Theme.textColor, 0.4)
                }
                PlasmaComponents3.Label {
                    id: emptyText
                    Layout.fillWidth: true
                    horizontalAlignment: Text.AlignHCenter
                    wrapMode: Text.Wrap
                    textFormat: Text.PlainText
                    font.weight: Font.DemiBold
                    text: i18n("No results for “%1”", search.engine.query.trim())
                }
                PlasmaComponents3.Label {
                    Layout.fillWidth: true
                    horizontalAlignment: Text.AlignHCenter
                    wrapMode: Text.Wrap
                    textFormat: Text.PlainText
                    opacity: 0.65
                    text: search.engine.filter !== "all" && search.engine.total > 0
                        ? i18np("There is one result of another kind.", "There are %1 results of other kinds.", search.engine.total)
                        : i18n("Check the spelling or try another word.")
                }
                FilterChip {
                    Layout.alignment: Qt.AlignHCenter
                    visible: search.engine.filter !== "all" && search.engine.total > 0
                    button: true
                    text: i18n("Show all results")
                    onClicked: search.engine.filter = "all"
                }
            }
        }
    }
}
