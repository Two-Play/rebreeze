/*
    Main window: navigation on the left, the page on the right on a
    slightly darker, rounded surface.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import ReBreeze.Settings
import ReBreeze.Ui

QQC2.ApplicationWindow {
    id: win

    width: Kirigami.Units.gridUnit * 62
    height: Kirigami.Units.gridUnit * 40
    minimumWidth: Kirigami.Units.gridUnit * 40
    minimumHeight: Kirigami.Units.gridUnit * 25
    visible: true
    title: page !== "" && Nav.entry(page) ? (Nav.entry(page).title + " – " + i18n("Settings")) : i18n("Settings")
    // see-through with the desktop blurred behind, when the shared glass
    // setting is on (ReBreeze.Ui)
    color: Style.windowBackground
    WindowGlass { window: win }

    // closing the window while a risky display change is not confirmed
    // takes it back (Sys.run is synchronous, so it finishes before exit)
    onClosing: {
        const item = pageLoader.item;
        if (item && item.countdown > 0 && item.undo) item.undo();
    }

    property string area: "system"
    // "" = the area's overview, "@name" = own page
    property string page: ""
    property string arg: ""
    property string query: ""
    // navigation that waits for the "unsaved changes" question
    property var pending: null
    // the search box is set back by the program (after "Cancel")
    property bool restoringSearch: false

    readonly property string pageKey: query !== "" ? "search" : area + "|" + page + "|" + arg

    function navigate(fn) {
        const item = pageLoader.item;
        if (item && item.dirty) {
            pending = fn;
            unsaved.open();
            return;
        }
        fn();
    }
    // ---- History: back and forward like a browser ----------------------
    property var history: []
    property var ahead: []
    // 1 = forward (new page), -1 = back; the page transition follows it
    property int direction: 1
    readonly property bool canGoBack: history.length > 0 || query !== ""
        || (pageLoader.item !== null && pageLoader.item.innerBack === true)
        || (page !== "" && Nav.landing[area] !== page)
    readonly property bool canGoForward: ahead.length > 0 && query === ""
    // where the page that is going back to was scrolled to
    property real pendingScroll: 0
    function here() {
        const view = pageLoader.item ? pageLoader.item.contentItem : null;
        return { area: area, page: page, arg: arg, scroll: view && view.contentY !== undefined ? view.contentY : 0 };
    }
    // the path above a page: back to the page before keeps its place
    function backToCategory(id) {
        const prev = history[history.length - 1];
        const item = pageLoader.item;
        if (prev && prev.area === id && prev.page === (Nav.landing[id] || "") && !(item && item.innerBack === true)) goBack();
        else openCategory(id);
    }
    function go(state) {
        pendingScroll = state.scroll || 0;
        sidebar.searchField.text = "";
        query = "";
        area = state.area;
        arg = state.arg;
        page = state.page;
        if (state.page === "") Desktop.refresh();
    }
    function show(areaId, pageId, argument) {
        navigate(() => {
            const next = { area: areaId, page: pageId, arg: argument || "" };
            const cur = here();
            if (query !== "" || cur.area !== next.area || cur.page !== next.page || cur.arg !== next.arg) {
                if (cur.area !== next.area || cur.page !== next.page || cur.arg !== next.arg)
                    history = history.concat([cur]).slice(-50);
                ahead = [];
            }
            direction = 1;
            go(next);
        });
    }
    function goBack() {
        // first the sub-pages inside a page, then the search, then the history
        const item = pageLoader.item;
        if (item && item.innerBack === true && item.goBack) {
            item.goBack();
            return;
        }
        if (query !== "") {
            sidebar.searchField.text = "";
            return;
        }
        navigate(() => {
            direction = -1;
            const cur = here();
            if (history.length > 0) {
                const prev = history[history.length - 1];
                history = history.slice(0, -1);
                ahead = ahead.concat([cur]);
                go(prev);
            } else if (page !== "" && Nav.landing[area] !== page) {
                ahead = ahead.concat([cur]);
                go({ area: area, page: Nav.landing[area] || "", arg: "" });
            }
        });
    }
    function goForward() {
        if (!canGoForward) return;
        navigate(() => {
            direction = 1;
            const next = ahead[ahead.length - 1];
            ahead = ahead.slice(0, -1);
            history = history.concat([here()]);
            go(next);
        });
    }
    function openCategory(id) {
        show(id, Nav.landing[id] || "", "");
    }
    // an own page ("@sound"), or a KDE module id ("kcm_mouse"), which
    // opens the own page that replaces it
    function openModule(id) {
        const e = Nav.entry(id);
        if (!e) return;
        show(Nav.areaOf(e.id), e.id, id === "kcm_touchpad" ? "touchpad" : (e.id === "@mouse" ? "mouse" : ""));
    }

    Shortcut {
        sequences: [StandardKey.Find]
        onActivated: sidebar.searchField.forceActiveFocus()
    }
    Shortcut {
        sequences: [StandardKey.Back, "Alt+Left"]
        enabled: win.canGoBack
        onActivated: win.goBack()
    }
    Shortcut {
        sequences: [StandardKey.Forward, "Alt+Right"]
        enabled: win.canGoForward
        onActivated: win.goForward()
    }
    // the side buttons of the mouse; other clicks pass through
    MouseArea {
        anchors.fill: parent
        z: 1000
        acceptedButtons: Qt.BackButton | Qt.ForwardButton
        onClicked: mouse => {
            if (mouse.button === Qt.BackButton) win.goBack();
            else win.goForward();
        }
    }

    Component.onCompleted: {
        // a module (kcm_mouse), an own page (@sound) or an area (network)
        // can be given at start
        if (startModule === "") return;
        if (Nav.entry(startModule)) openModule(startModule);
        else if (Nav.areas.some(a => a.id === startModule)) openCategory(startModule);
    }

    RowLayout {
        anchors.fill: parent
        spacing: 0

        Sidebar {
            id: sidebar
            current: win.query === "" ? win.area : ""
            Layout.preferredWidth: Style.sidebarWidth
            Layout.maximumWidth: Style.sidebarWidth
            Layout.fillWidth: false
            Layout.fillHeight: true
            Layout.topMargin: Kirigami.Units.smallSpacing
            onCategoryClicked: id => win.openCategory(id)
            onModuleRequested: id => win.openModule(id)
            onSearchAccepted: { const item = pageLoader.item; if (win.query !== "" && item && item.openFirst) item.openFirst(); }
            onSearchChanged: text => { if (!win.restoringSearch) win.navigate(() => { win.query = text.trim(); }); }
        }

        // content surface, rounded towards the window
        ContentSurface {
            Layout.topMargin: Kirigami.Units.smallSpacing

            Loader {
                id: pageLoader
                objectName: "pageLoader"
                anchors.fill: parent
                clip: true

                // a new page rises in, going back it comes from the left
                transform: Translate { id: shift }
                ParallelAnimation {
                    id: enter
                    NumberAnimation { target: pageLoader; property: "opacity"; from: 0; to: 1; duration: Style.animDuration; easing.type: Easing.OutCubic }
                    NumberAnimation { target: shift; property: "x"; to: 0; duration: Style.animDuration; easing.type: Easing.OutCubic }
                    NumberAnimation { target: shift; property: "y"; to: 0; duration: Style.animDuration; easing.type: Easing.OutCubic }
                }
                onLoaded: {
                    // own pages: the argument (mouse/touchpad) and links
                    if (source != "") {
                        if (item.kind !== undefined) item.kind = win.arg;
                        if (item.categoryClicked) item.categoryClicked.connect(id => win.backToCategory(id));
                        if (item.moduleClicked) item.moduleClicked.connect(id => win.openModule(id));
                    }
                    shift.x = win.direction < 0 ? -Kirigami.Units.gridUnit * 1.5 : 0;
                    shift.y = win.direction < 0 ? 0 : Kirigami.Units.gridUnit;
                    enter.restart();
                    win.direction = 1;
                    if (win.pendingScroll > 0) restoreScroll.restart();
                }

                // once the page is laid out far enough (or after a second)
                Timer {
                    id: restoreScroll
                    property int tries: 0
                    interval: 40
                    repeat: true
                    onRunningChanged: if (running) tries = 0
                    onTriggered: {
                        const view = pageLoader.item ? pageLoader.item.contentItem : null;
                        if (!view || view.contentHeight === undefined) { stop(); return; }
                        const most = view.contentHeight - view.height;
                        if (most < win.pendingScroll && ++tries < 25) return;
                        view.contentY = Math.max(0, Math.min(win.pendingScroll, most));
                        win.pendingScroll = 0;
                        stop();
                    }
                }

                property string key: win.pageKey
                onKeyChanged: Qt.callLater(reload)
                Component.onCompleted: reload()

                property string loadedKey: ""
                function reload() {
                    if (loadedKey === key) return;
                    loadedKey = key;
                    sourceComponent = undefined;
                    source = "";
                    const e = win.page !== "" ? Nav.entry(win.page) : null;
                    if (win.query !== "") sourceComponent = searchPage;
                    else if (e) source = "qrc:/qml/" + e.file + ".qml";
                    else if (win.area === "appearance") sourceComponent = personalizationPage;
                    else if (win.area === "system") sourceComponent = systemPage;
                    else sourceComponent = categoryPage;
                }
            }
        }
    }

    Component {
        id: categoryPage
        CategoryPage {
            areaId: win.area
            onModuleClicked: id => win.openModule(id)
        }
    }
    Component {
        id: systemPage
        SystemPage {
            onModuleClicked: id => win.openModule(id)
        }
    }
    Component {
        id: personalizationPage
        PersonalizationPage {
            onModuleClicked: id => win.openModule(id)
        }
    }
    Component {
        id: searchPage
        SearchPage {
            query: win.query
            onModuleClicked: id => win.openModule(id)
        }
    }
    // ---- Leaving a page with unsaved changes ----------------------------
    ConfirmDialog {
        id: unsaved
        title: i18n("Apply the changes?")
        text: i18n("The settings on this page were changed but not applied yet.")
        acceptText: i18n("Apply")
        acceptIcon: "dialog-ok-apply"
        otherText: i18n("Discard")
        otherIcon: "edit-delete"
        onOther: finish(false)
        onAccepted: finish(true)
        onRejected: {
            // search text that triggered this goes back; that must not ask again
            win.pending = null;
            win.restoringSearch = true;
            sidebar.searchField.text = win.query;
            win.restoringSearch = false;
        }
        function finish(apply) {
            const item = pageLoader.item;
            const fn = win.pending;
            win.pending = null;
            close();
            if (item && apply && item.apply) {
                // pages that save in the background say so with applied(ok):
                // only go on when that worked
                if (item.applied) {
                    const done = ok => {
                        item.applied.disconnect(done);
                        if (ok && fn) fn();
                    };
                    item.applied.connect(done);
                    item.apply();
                    return;
                }
                item.apply();
            } else if (item && !apply && item.reset) {
                item.reset();
            }
            if (fn) fn();
        }
    }
}
