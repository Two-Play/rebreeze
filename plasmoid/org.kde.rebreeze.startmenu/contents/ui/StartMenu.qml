/*
    The start menu popup: search on top, then one of three pages
    (home with pinned apps and recommended files, all apps, search results),
    and a footer with the user and the power button.

    Keyboard: the search field has the focus when the menu opens, so typing
    searches at once. Arrow keys move through results (or into the pinned
    grid), Enter starts, Ctrl+Enter opens the place of a result, Tab leads to
    its actions and Shift+Tab to the filter (SearchPage.qml). Escape clears
    the search, then goes back, then closes. In the grids and lists, any
    printable key goes back into the search.
    SPDX-License-Identifier: LGPL-2.1-or-later
*/
import QtQuick
import QtQuick.Layouts

import org.kde.plasma.plasmoid
import org.kde.kirigami as Kirigami
import org.kde.plasma.components as PlasmaComponents3
import org.kde.plasma.extras as PlasmaExtras
import org.kde.coreaddons as KCoreAddons

PlasmaExtras.Representation {
    id: menu

    // "home" or "all"; search results show whenever there is a query
    property string page: "home"
    readonly property bool searching: searchField.text.trim() !== ""
    readonly property int pad: Kirigami.Units.gridUnit + Kirigami.Units.smallSpacing

    collapseMarginsHint: true
    readonly property real wantedWidth: Kirigami.Units.gridUnit * 36
    // never taller than the screen can show (small screens)
    readonly property real wantedHeight: Math.min(Kirigami.Units.gridUnit * 39, Math.max(Kirigami.Units.gridUnit * 20, Screen.desktopAvailableHeight - Kirigami.Units.gridUnit * 4))
    Layout.preferredWidth: wantedWidth
    Layout.minimumWidth: wantedWidth
    Layout.maximumWidth: wantedWidth
    Layout.preferredHeight: wantedHeight
    Layout.minimumHeight: wantedHeight
    Layout.maximumHeight: wantedHeight

    // ── open / close ──────────────────────────────────────────────────────
    function reset() {
        actionMenu.close();
        searchField.clear();
        page = "home";
        homePage.reset();
        allAppsPage.reset();
    }
    Connections {
        target: root
        function onExpandedChanged() {
            menu.reset();
            if (root.expanded)
                searchField.input.forceActiveFocus();
        }
    }
    Component.onCompleted: searchField.input.forceActiveFocus()

    function launched() {
        root.expanded = false;
    }

    // Printable keys typed while a grid or list has the focus go to the search
    function typeToSearch(event) {
        if (event.text === "" || (event.modifiers & (Qt.ControlModifier | Qt.AltModifier | Qt.MetaModifier)))
            return false;
        const c = event.text.charCodeAt(0);
        if (c < 32 || c === 127)
            return false;
        searchField.input.forceActiveFocus();
        searchField.insertText(event.text);
        return true;
    }
    function focusSearch() {
        searchField.input.forceActiveFocus();
    }

    onSearchingChanged: {
        if (!searching && !searchField.input.activeFocus)
            searchField.input.forceActiveFocus();
    }

    // ── context menu (shared) ─────────────────────────────────────────────
    ActionMenu {
        id: actionMenu
    }
    // Entries for an app: pin/unpin, plus whatever the caller adds
    function pinEntries(favoriteId) {
        if (!root.canPin(favoriteId))
            return [];
        return root.isPinned(favoriteId)
            ? [{ text: i18n("Unpin from Start"), icon: "window-unpin", run: () => root.unpin(favoriteId) }]
            : [{ text: i18n("Pin to Start"), icon: "pin", run: () => root.pin(favoriteId) }];
    }
    function showContextMenu(item, x, y, ownEntries, modelActions, model, row) {
        actionMenu.show(item, x, y, ownEntries, modelActions, (actionId, argument) => {
            if (model.trigger(row, actionId, argument))
                menu.launched();
        });
    }

    // ── layout ────────────────────────────────────────────────────────────
    ColumnLayout {
        anchors.fill: parent
        spacing: 0

        SearchField {
            id: searchField
            Layout.fillWidth: true
            Layout.topMargin: menu.pad + Kirigami.Units.smallSpacing
            Layout.leftMargin: menu.pad + Kirigami.Units.largeSpacing
            Layout.rightMargin: menu.pad + Kirigami.Units.largeSpacing
            placeholder: i18n("Search for apps, settings and files")
            onTextChanged: root.search.query = text

            onKeyPressed: event => {
                switch (event.key) {
                case Qt.Key_Down:
                    if (menu.searching)
                        searchPage.move(1);
                    else
                        menu.currentPage().enterFromTop();
                    event.accepted = true;
                    break;
                case Qt.Key_Up:
                    if (menu.searching) {
                        searchPage.move(-1);
                        event.accepted = true;
                    }
                    break;
                case Qt.Key_Tab:
                    if (menu.searching)
                        searchPage.focusActions();
                    else
                        menu.currentPage().enterFromTop();
                    event.accepted = true;
                    break;
                case Qt.Key_Backtab:
                    if (menu.searching)
                        searchPage.focusChips();
                    else
                        footer.focusLast();
                    event.accepted = true;
                    break;
                case Qt.Key_Return:
                case Qt.Key_Enter:
                    if (!menu.searching)
                        ;
                    else if (event.modifiers & Qt.ControlModifier)
                        searchPage.openLocation();
                    else
                        searchPage.triggerCurrent();
                    event.accepted = true;
                    break;
                case Qt.Key_Menu:
                    if (menu.searching) {
                        searchPage.openCurrentMenu();
                        event.accepted = true;
                    }
                    break;
                case Qt.Key_Escape:
                    if (searchField.text !== "")
                        searchField.clear();
                    else if (menu.page === "all" && allAppsPage.goBack())
                        ; // out of the category, still in "All apps"
                    else if (menu.page !== "home")
                        menu.page = "home";
                    else
                        root.expanded = false;
                    event.accepted = true;
                    break;
                }
            }
        }

        Item {
            id: pages
            Layout.fillWidth: true
            Layout.fillHeight: true
            Layout.topMargin: Kirigami.Units.largeSpacing * 1.5
            clip: true

            // Page changes slide a little (no fades on hover anywhere)
            HomePage {
                id: homePage
                width: pages.width
                height: pages.height
                visible: !menu.searching && x > -width
                x: menu.page === "home" ? 0 : -width
                Behavior on x { NumberAnimation { duration: Kirigami.Units.longDuration; easing.type: Easing.OutCubic } }
            }
            AllAppsPage {
                id: allAppsPage
                width: pages.width
                height: pages.height
                visible: !menu.searching && x < width
                x: menu.page === "all" ? 0 : width
                Behavior on x { NumberAnimation { duration: Kirigami.Units.longDuration; easing.type: Easing.OutCubic } }
            }
            SearchPage {
                id: searchPage
                anchors.fill: parent
                visible: menu.searching
            }
        }

        Footer {
            id: footer
            Layout.fillWidth: true
        }
    }

    // what "All apps" shows, set by the home page
    function showAllApps() {
        allAppsPage.showOverview();
    }
    function showCategory(row) {
        allAppsPage.showFromHome(row);
    }

    function currentPage() {
        return page === "all" ? allAppsPage : homePage;
    }

    // ── drag ghost for reordering pinned apps ─────────────────────────────
    Item {
        id: dragGhost
        z: 1000
        visible: false
        width: Kirigami.Units.iconSizes.large
        height: width
        property var iconSource
        Rectangle {
            anchors.fill: parent
            anchors.margins: -Kirigami.Units.smallSpacing
            radius: Kirigami.Units.cornerRadius + 2
            color: Qt.alpha(Kirigami.Theme.backgroundColor, 0.85)
            border.width: 1
            border.color: root.hairline
        }
        Kirigami.Icon {
            anchors.fill: parent
            source: dragGhost.iconSource
        }
    }
    function dragStarted(iconSource) {
        dragGhost.iconSource = iconSource;
        dragGhost.visible = true;
    }
    function dragMoved(scenePos) {
        const p = menu.mapFromItem(null, scenePos.x, scenePos.y);
        dragGhost.x = p.x - dragGhost.width / 2;
        dragGhost.y = p.y - dragGhost.height / 2;
    }
    function dragEnded() {
        dragGhost.visible = false;
    }
}
