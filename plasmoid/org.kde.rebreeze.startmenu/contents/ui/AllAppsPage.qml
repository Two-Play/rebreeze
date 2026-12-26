/*
    All apps: an alphabetical list with a letter above each group. A click on
    a letter opens a letter grid to jump to another group.
    Or by category: the categories of the application menu, each opening the
    list of its apps.
    SPDX-License-Identifier: LGPL-2.1-or-later
*/
import QtQuick
import QtQuick.Layouts

import org.kde.plasma.plasmoid
import org.kde.kirigami as Kirigami
import org.kde.plasma.components as PlasmaComponents3

Item {
    id: allApps

    // opened from a block of the home page: "Back" leads there again
    property bool fromHome: false
    readonly property bool byCategory: fromHome || Plasmoid.configuration.allAppsByCategory
    // the open category (a row of the root model), -1 in the overview
    property int categoryRow: -1
    property var categoryModel: null
    readonly property bool overview: byCategory && categoryRow < 0
    // what the list of apps shows
    readonly property var listModel: byCategory ? categoryModel : root.appsModel

    // the first row that is a category: before it come "All applications"
    // (shown by A–Z) and a separator without a name
    function firstCategory() {
        for (let i = 1; i < root.rootModel.count; ++i) {
            if (root.rootModel.labelForRow(i) !== "")
                return i;
        }
        return 0;
    }
    function openCategory(row) {
        categoryModel = root.rootModel.modelForRow(row);
        categoryRow = row;
        list.currentIndex = 0;
        list.positionViewAtBeginning();
    }
    // from a category to the overview; false if there is nothing to leave
    function goBack() {
        if (fromHome || !byCategory || categoryRow < 0)
            return false;
        categories.currentIndex = categoryRow;
        categoryRow = -1;
        categoryModel = null;
        return true;
    }
    // leave a category that was opened from the home page
    function showOverview() {
        fromHome = false;
        categoryRow = -1;
        categoryModel = null;
        categories.currentIndex = firstCategory();
        list.currentIndex = 0;
        list.positionViewAtBeginning();
    }
    function showFromHome(row) {
        picker.visible = false;
        fromHome = true;
        openCategory(row);
    }
    function setByCategory(on) {
        categoryRow = -1;
        categoryModel = null;
        picker.visible = false;
        Plasmoid.configuration.allAppsByCategory = on;
        categories.currentIndex = firstCategory();
        list.currentIndex = 0;
        list.positionViewAtBeginning();
    }
    // the categories are rebuilt when programs come or go
    Connections {
        target: root.rootModel
        function onRefreshed() { allApps.fromHome = false; allApps.categoryRow = -1; allApps.categoryModel = null; }
    }

    function reset() {
        fromHome = false;
        categoryRow = -1;
        categoryModel = null;
        categories.currentIndex = firstCategory();
        categories.positionViewAtBeginning();
        list.currentIndex = 0;
        list.positionViewAtBeginning();
        picker.visible = false;
    }
    function enterFromTop() {
        if (overview) {
            categories.forceActiveFocus();
        } else if (list.count > 0) {
            list.forceActiveFocus();
            list.positionViewAtIndex(list.currentIndex, ListView.Contain);
        }
    }

    // Group letter of an app name: A–Z (accents folded), "#" for the rest
    function letterOf(name) {
        let c = String(name || "").charAt(0);
        try {
            c = c.normalize("NFD").charAt(0);
        } catch (e) {}
        c = c.toUpperCase();
        return c >= "A" && c <= "Z" ? c : (c.toLowerCase() !== c ? c : "#");
    }

    // first row of every letter, for the letter grid
    property var letterRows: ({})
    function updateLetters() {
        const rows = {};
        const model = root.appsModel;
        for (let i = 0; model && i < model.count; ++i) {
            const l = letterOf(model.labelForRow(i));
            if (rows[l] === undefined)
                rows[l] = i;
        }
        letterRows = rows;
    }
    Connections {
        target: root.appsModel
        function onCountChanged() { allApps.updateLetters(); }
        function onModelReset() { allApps.updateLetters(); }
    }
    Connections {
        target: root
        function onAppsModelChanged() { allApps.updateLetters(); }
    }
    Component.onCompleted: updateLetters()

    ColumnLayout {
        anchors.fill: parent
        spacing: Kirigami.Units.smallSpacing

        SectionHeader {
            Layout.fillWidth: true
            Layout.leftMargin: menu.pad + Kirigami.Units.largeSpacing * 2
            Layout.rightMargin: menu.pad + Kirigami.Units.largeSpacing
            title: allApps.categoryRow >= 0 ? root.rootModel.labelForRow(allApps.categoryRow) : i18n("All apps")
            buttonText: i18n("Back")
            buttonIcon: "go-previous-symbolic"
            buttonIconFirst: true
            onButtonClicked: {
                if (!allApps.goBack())
                    menu.page = "home";
                menu.focusSearch();
            }
        }

        // how the apps are arranged
        Row {
            visible: allApps.categoryRow < 0
            Layout.leftMargin: menu.pad + Kirigami.Units.largeSpacing * 2
            Layout.topMargin: Kirigami.Units.smallSpacing
            spacing: Kirigami.Units.smallSpacing
            PillButton {
                text: i18n("A–Z")
                checked: !allApps.byCategory
                onClicked: allApps.setByCategory(false)
            }
            PillButton {
                text: i18n("Categories")
                checked: allApps.byCategory
                onClicked: allApps.setByCategory(true)
            }
        }

        // ── the categories ────────────────────────────────────────────────
        ListView {
            id: categories
            visible: allApps.overview
            Layout.fillWidth: true
            Layout.fillHeight: true
            Layout.topMargin: Kirigami.Units.smallSpacing
            leftMargin: menu.pad + Kirigami.Units.smallSpacing
            rightMargin: menu.pad + Kirigami.Units.smallSpacing
            bottomMargin: Kirigami.Units.largeSpacing
            clip: true
            model: root.rootModel
            keyNavigationEnabled: true
            highlightFollowsCurrentItem: false
            boundsBehavior: Flickable.StopAtBounds
            Accessible.role: Accessible.List
            Accessible.name: i18n("Categories")
            PlasmaComponents3.ScrollBar.vertical: PlasmaComponents3.ScrollBar {}

            delegate: ItemRow {
                required property int index
                required property var model
                readonly property bool isCategory: index > 0 && !!model.display
                width: ListView.view.width - ListView.view.leftMargin - ListView.view.rightMargin
                visible: isCategory
                height: isCategory ? implicitHeight : 0
                title: model.display || ""
                iconSource: model.decoration
                current: ListView.isCurrentItem && ListView.view.activeFocus
                onActivated: allApps.openCategory(index)
            }

            onCurrentItemChanged: if (activeFocus && currentItem) positionViewAtIndex(currentIndex, ListView.Contain)

            Keys.onPressed: event => {
                switch (event.key) {
                case Qt.Key_Up:
                    if (currentIndex <= allApps.firstCategory()) {
                        menu.focusSearch();
                        event.accepted = true;
                    }
                    return;
                case Qt.Key_Return:
                case Qt.Key_Enter:
                case Qt.Key_Right:
                    allApps.openCategory(currentIndex);
                    list.forceActiveFocus();
                    event.accepted = true;
                    return;
                case Qt.Key_Escape:
                case Qt.Key_Backspace:
                    menu.page = "home";
                    menu.focusSearch();
                    event.accepted = true;
                    return;
                case Qt.Key_Tab:
                    footer.focusFirst();
                    event.accepted = true;
                    return;
                case Qt.Key_Backtab:
                    menu.focusSearch();
                    event.accepted = true;
                    return;
                }
                if (menu.typeToSearch(event))
                    event.accepted = true;
            }
        }

        ListView {
            id: list
            visible: !allApps.overview
            Layout.fillWidth: true
            Layout.fillHeight: true
            Layout.topMargin: Kirigami.Units.smallSpacing
            leftMargin: menu.pad + Kirigami.Units.smallSpacing
            rightMargin: menu.pad + Kirigami.Units.smallSpacing
            bottomMargin: Kirigami.Units.largeSpacing
            clip: true
            model: allApps.listModel
            keyNavigationEnabled: true
            highlightFollowsCurrentItem: false
            boundsBehavior: Flickable.StopAtBounds
            reuseItems: true
            Accessible.role: Accessible.List
            Accessible.name: i18n("All apps")

            PlasmaComponents3.ScrollBar.vertical: PlasmaComponents3.ScrollBar {}

            delegate: Column {
                id: entry
                required property int index
                required property var model
                readonly property string letter: allApps.letterOf(model.display)
                readonly property bool firstOfLetter: !allApps.byCategory && (index === 0
                    || allApps.letterOf(root.appsModel.labelForRow(index - 1)) !== letter)
                readonly property string favoriteId: model.favoriteId || ""
                readonly property var actionList: model.actionList || []
                width: ListView.view.width - ListView.view.leftMargin - ListView.view.rightMargin

                // letter header: click to jump
                Item {
                    visible: entry.firstOfLetter
                    width: parent.width
                    height: visible ? Kirigami.Units.gridUnit * 2.2 : 0
                    Rectangle {
                        anchors { left: parent.left; verticalCenter: parent.verticalCenter }
                        anchors.leftMargin: Kirigami.Units.smallSpacing
                        width: Math.max(height, letterLabel.implicitWidth + Kirigami.Units.largeSpacing * 2)
                        height: Kirigami.Units.gridUnit * 1.6
                        radius: Kirigami.Units.cornerRadius + 1
                        color: letterArea.pressed ? root.pressFill : letterArea.containsMouse ? root.hoverFill : "transparent"
                        PlasmaComponents3.Label {
                            id: letterLabel
                            anchors.centerIn: parent
                            text: entry.letter
                            font.weight: Font.DemiBold
                        }
                        MouseArea {
                            id: letterArea
                            anchors.fill: parent
                            hoverEnabled: true
                            Accessible.role: Accessible.Button
                            Accessible.name: i18n("Jump to a letter")
                            onClicked: picker.visible = true
                        }
                    }
                }

                ItemRow {
                    id: appRow
                    width: parent.width
                    title: entry.model.display || ""
                    iconSource: entry.model.decoration
                    current: entry.ListView.isCurrentItem && entry.ListView.view.activeFocus
                    onActivated: {
                        if (allApps.listModel.trigger(entry.index, "", null))
                            menu.launched();
                    }
                    onContextMenuRequested: (x, y) => allApps.showMenu(entry, appRow, x, y)
                }
            }

            onCurrentItemChanged: if (activeFocus && currentItem) positionViewAtIndex(currentIndex, ListView.Contain)

            Keys.onPressed: event => {
                switch (event.key) {
                case Qt.Key_Up:
                    if (currentIndex <= 0) {
                        menu.focusSearch();
                        event.accepted = true;
                    }
                    return;
                case Qt.Key_Return:
                case Qt.Key_Enter:
                    if (allApps.listModel.trigger(currentIndex, "", null))
                        menu.launched();
                    event.accepted = true;
                    return;
                case Qt.Key_Menu:
                    if (currentItem)
                        allApps.showMenu(currentItem, currentItem, currentItem.width / 2, currentItem.height / 2);
                    event.accepted = true;
                    return;
                case Qt.Key_Escape:
                case Qt.Key_Backspace:
                    if (allApps.goBack()) {
                        categories.forceActiveFocus();
                    } else {
                        menu.page = "home";
                        menu.focusSearch();
                    }
                    event.accepted = true;
                    return;
                case Qt.Key_Tab:
                    footer.focusFirst();
                    event.accepted = true;
                    return;
                case Qt.Key_Backtab:
                    menu.focusSearch();
                    event.accepted = true;
                    return;
                }
                if (menu.typeToSearch(event))
                    event.accepted = true;
            }
        }
    }

    function showMenu(entry, item, x, y) {
        menu.showContextMenu(item, x, y, menu.pinEntries(entry.favoriteId), entry.actionList,
                             listModel, entry.index);
    }

    // ── letter grid ───────────────────────────────────────────────────────
    Rectangle {
        id: picker
        objectName: "letterPicker"
        anchors.fill: parent
        visible: false
        color: root.darkTheme ? Qt.alpha("#101012", 0.92) : Qt.alpha("#f7f7f8", 0.94)
        onVisibleChanged: {
            if (visible) {
                pickerGrid.current = pickerGrid.firstPresent();
                pickerGrid.forceActiveFocus();
            } else {
                allApps.enterFromTop();   // the focus must not stay in the hidden grid
            }
        }

        // jump to a letter (mouse and keyboard)
        function choose(letter) {
            const row = allApps.letterRows[letter];
            if (row === undefined) return;
            picker.visible = false;
            list.currentIndex = row;
            list.positionViewAtIndex(row, ListView.Beginning);
            list.forceActiveFocus();
        }

        MouseArea {
            anchors.fill: parent
            onClicked: picker.visible = false
        }

        Grid {
            id: pickerGrid
            objectName: "letterGrid"
            anchors.centerIn: parent
            columns: 4
            spacing: Kirigami.Units.smallSpacing
            readonly property var letters: ["#", "A", "B", "C", "D", "E", "F", "G", "H", "I", "J", "K", "L", "M",
                                            "N", "O", "P", "Q", "R", "S", "T", "U", "V", "W", "X", "Y", "Z"]
            // the letter the keyboard is on
            property int current: 0
            Keys.onEscapePressed: picker.visible = false
            Accessible.role: Accessible.List
            Accessible.name: i18n("Jump to a letter")

            function present(i) { return allApps.letterRows[letters[i]] !== undefined; }
            function firstPresent() {
                for (let i = 0; i < letters.length; ++i) if (present(i)) return i;
                return 0;
            }
            // one step in the direction; letters without apps are skipped
            function move(dx, dy) {
                const step = dx + dy * columns;
                let i = current + step;
                while (i >= 0 && i < letters.length && !present(i)) i += step;
                if (i >= 0 && i < letters.length) current = i;
            }
            Keys.onPressed: event => {
                if (event.key === Qt.Key_Left) move(-1, 0);
                else if (event.key === Qt.Key_Right) move(1, 0);
                else if (event.key === Qt.Key_Up) move(0, -1);
                else if (event.key === Qt.Key_Down) move(0, 1);
                else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter || event.key === Qt.Key_Space) picker.choose(letters[current]);
                else return;
                event.accepted = true;
            }

            Repeater {
                model: pickerGrid.letters
                Rectangle {
                    required property string modelData
                    required property int index
                    readonly property bool selected: pickerGrid.activeFocus && pickerGrid.current === index
                    readonly property bool present: allApps.letterRows[modelData] !== undefined
                    width: Kirigami.Units.gridUnit * 3
                    height: Kirigami.Units.gridUnit * 2.4
                    radius: Kirigami.Units.cornerRadius + 2
                    color: !present ? "transparent"
                         : letterButton.pressed ? root.pressFill
                         : letterButton.containsMouse || selected ? root.hoverFill : "transparent"
                    border.width: selected ? 2 : 0
                    border.color: Kirigami.Theme.focusColor
                    PlasmaComponents3.Label {
                        anchors.centerIn: parent
                        text: parent.modelData
                        font.pointSize: Kirigami.Theme.defaultFont.pointSize * 1.3
                        font.weight: Font.DemiBold
                        opacity: parent.present ? 1 : 0.3
                    }
                    MouseArea {
                        id: letterButton
                        anchors.fill: parent
                        hoverEnabled: parent.present
                        enabled: parent.present
                        Accessible.role: Accessible.Button
                        Accessible.name: parent.modelData
                        onClicked: picker.choose(parent.modelData)
                    }
                }
            }
        }
    }
}
