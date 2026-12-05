/*
    Main window: navigation on the left, the page on the right on a
    slightly darker, rounded surface (like the Windows 11 settings).

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import ReBreeze.Settings

QQC2.ApplicationWindow {
    id: win

    width: Kirigami.Units.gridUnit * 62
    height: Kirigami.Units.gridUnit * 40
    minimumWidth: Kirigami.Units.gridUnit * 40
    minimumHeight: Kirigami.Units.gridUnit * 25
    visible: true
    title: page !== "" && Nav.entry(page) ? (Nav.entry(page).title + " – " + i18n("Settings")) : i18n("Settings")
    color: Style.window

    property string area: "system"
    // "" = the area's overview, "@name" = own page, otherwise a KDE module
    property string page: ""
    property string arg: ""
    property string query: ""
    readonly property string moduleId: page !== "" && !Nav.isOwn(page) ? page : ""
    // navigation that waits for the "unsaved changes" question
    property var pending: null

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
    function here() {
        return { area: area, page: page, arg: arg };
    }
    function go(state) {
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
    // an own page ("@sound") or a KDE module; full: always the KDE module,
    // even if an own page replaces it
    function openModule(id, full) {
        if (Nav.isOwn(id)) {
            if (!Nav.own[id]) return;
            show(Nav.areaOf(id), id, id === "@mouse" ? "mouse" : "");
            return;
        }
        const m = Catalog.module(id);
        if (!m.id) return;
        const own = full ? undefined : Nav.replaced[id];
        if (own) {
            show(Nav.areaOf(own), own, id === "kcm_touchpad" ? "touchpad" : id === "kcm_mouse" ? "mouse" : "");
            return;
        }
        if (!m.qml) {
            ModuleHost.openExternal(id);
            return;
        }
        show(Nav.areaOf(id), id, "");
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
        if (Nav.isOwn(startModule) || Catalog.module(startModule).id) openModule(startModule);
        else if (Nav.areas.some(a => a.id === startModule)) openCategory(startModule);
    }

    RowLayout {
        anchors.fill: parent
        spacing: 0

        Sidebar {
            id: sidebar
            current: win.query === "" ? win.area : ""
            Layout.preferredWidth: Kirigami.Units.gridUnit * 15
            Layout.maximumWidth: Kirigami.Units.gridUnit * 15
            Layout.fillWidth: false
            Layout.fillHeight: true
            Layout.topMargin: Kirigami.Units.smallSpacing
            onCategoryClicked: id => win.openCategory(id)
            onSearchChanged: text => win.navigate(() => { win.query = text.trim(); })
        }

        // content surface, rounded towards the window like Windows 11
        Rectangle {
            Layout.fillWidth: true
            Layout.fillHeight: true
            Layout.topMargin: Kirigami.Units.smallSpacing
            color: Style.content
            radius: Style.radius * 2
            border.color: Style.cardBorder
            // only the top-left corner shows rounded: extend past the edges
            Layout.rightMargin: -radius
            Layout.bottomMargin: -radius

            Loader {
                id: pageLoader
                objectName: "pageLoader"
                anchors.fill: parent
                anchors.rightMargin: parent.radius
                anchors.bottomMargin: parent.radius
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
                    shift.x = win.direction < 0 ? -Kirigami.Units.gridUnit * 1.5 : 0;
                    shift.y = win.direction < 0 ? 0 : Kirigami.Units.gridUnit;
                    enter.restart();
                    win.direction = 1;
                }

                property string key: win.pageKey
                onKeyChanged: Qt.callLater(reload)
                Component.onCompleted: reload()

                property string loadedKey: ""
                function reload() {
                    if (loadedKey === key) return;
                    loadedKey = key;
                    sourceComponent = undefined;
                    if (win.query !== "") sourceComponent = searchPage;
                    else if (Nav.isOwn(win.page)) sourceComponent = ownPages[win.page] || null;
                    else if (win.page !== "") sourceComponent = modulePage;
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
    Component {
        id: modulePage
        ModulePage {
            moduleId: win.moduleId
            onCategoryClicked: id => win.openCategory(id)
        }
    }
    // own pages; their "All settings" links open the full KDE module
    Component {
        id: own_mouse
        MousePage {
            kind: win.arg
            onCategoryClicked: id => win.openCategory(id)
            onModuleClicked: id => win.openModule(id, true)
        }
    }
    Component {
        id: own_sound
        SoundPage {
            onCategoryClicked: id => win.openCategory(id)
            onModuleClicked: id => win.openModule(id, true)
        }
    }
    Component {
        id: own_controller
        ControllerPage {
            onCategoryClicked: id => win.openCategory(id)
            onModuleClicked: id => win.openModule(id, true)
        }
    }
    Component {
        id: own_display
        DisplayPage {
            onCategoryClicked: id => win.openCategory(id)
            onModuleClicked: id => win.openModule(id, true)
        }
    }
    Component {
        id: own_notifications
        NotificationsPage {
            onCategoryClicked: id => win.openCategory(id)
            onModuleClicked: id => win.openModule(id, true)
        }
    }
    Component {
        id: own_power
        PowerPage {
            onCategoryClicked: id => win.openCategory(id)
            onModuleClicked: id => win.openModule(id, true)
        }
    }
    Component {
        id: own_nightlight
        NightLightPage {
            onCategoryClicked: id => win.openCategory(id)
            onModuleClicked: id => win.openModule(id, true)
        }
    }
    Component {
        id: own_multitasking
        MultitaskingPage {
            onCategoryClicked: id => win.openCategory(id)
            onModuleClicked: id => win.openModule(id, true)
        }
    }
    Component {
        id: own_about
        AboutPage {
            onCategoryClicked: id => win.openCategory(id)
            onModuleClicked: id => win.openModule(id, true)
        }
    }
    Component {
        id: own_bluetooth
        BluetoothPage {
            onCategoryClicked: id => win.openCategory(id)
            onModuleClicked: id => win.openModule(id, true)
        }
    }
    Component {
        id: own_keyboard
        KeyboardPage {
            onCategoryClicked: id => win.openCategory(id)
            onModuleClicked: id => win.openModule(id, true)
        }
    }
    Component {
        id: own_network
        NetworkPage {
            onCategoryClicked: id => win.openCategory(id)
            onModuleClicked: id => win.openModule(id, true)
        }
    }
    Component {
        id: own_lockscreen
        LockScreenPage {
            onCategoryClicked: id => win.openCategory(id)
            onModuleClicked: id => win.openModule(id, true)
        }
    }
    Component {
        id: own_account
        AccountPage {
            onCategoryClicked: id => win.openCategory(id)
            onModuleClicked: id => win.openModule(id, true)
        }
    }
    Component {
        id: own_datetime
        DateTimePage {
            onCategoryClicked: id => win.openCategory(id)
            onModuleClicked: id => win.openModule(id, true)
        }
    }
    Component {
        id: own_defaultapps
        DefaultAppsPage {
            onCategoryClicked: id => win.openCategory(id)
            onModuleClicked: id => win.openModule(id, true)
        }
    }
    Component {
        id: own_autostart
        AutostartPage {
            onCategoryClicked: id => win.openCategory(id)
            onModuleClicked: id => win.openModule(id, true)
        }
    }
    Component {
        id: own_filesearch
        FileSearchPage {
            onCategoryClicked: id => win.openCategory(id)
            onModuleClicked: id => win.openModule(id, true)
        }
    }
    Component {
        id: own_themes
        ThemesPage {
            onCategoryClicked: id => win.openCategory(id)
            onModuleClicked: id => win.openModule(id, true)
        }
    }
    Component {
        id: own_wallpaper
        WallpaperPage {
            onCategoryClicked: id => win.openCategory(id)
            onModuleClicked: id => win.openModule(id, true)
        }
    }
    Component {
        id: own_fonts
        FontsPage {
            onCategoryClicked: id => win.openCategory(id)
            onModuleClicked: id => win.openModule(id, true)
        }
    }
    Component {
        id: own_accessibility
        AccessibilityPage {
            onCategoryClicked: id => win.openCategory(id)
            onModuleClicked: id => win.openModule(id, true)
        }
    }
    Component {
        id: own_printers
        PrintersPage {
            onCategoryClicked: id => win.openCategory(id)
            onModuleClicked: id => win.openModule(id, true)
        }
    }
    Component {
        id: own_shortcuts
        ShortcutsPage {
            onCategoryClicked: id => win.openCategory(id)
            onModuleClicked: id => win.openModule(id, true)
        }
    }
    Component {
        id: own_effects
        EffectsPage {
            onCategoryClicked: id => win.openCategory(id)
            onModuleClicked: id => win.openModule(id, true)
        }
    }
    Component {
        id: own_daynight
        DayNightPage {
            onCategoryClicked: id => win.openCategory(id)
            onModuleClicked: id => win.openModule(id, true)
        }
    }
    Component {
        id: own_splash
        SplashPage {
            onCategoryClicked: id => win.openCategory(id)
            onModuleClicked: id => win.openModule(id, true)
        }
    }
    Component {
        id: own_services
        ServicesPage {
            onCategoryClicked: id => win.openCategory(id)
            onModuleClicked: id => win.openModule(id, true)
        }
    }
    Component {
        id: own_wallet
        WalletPage {
            onCategoryClicked: id => win.openCategory(id)
            onModuleClicked: id => win.openModule(id, true)
        }
    }
    Component {
        id: own_activities
        ActivitiesPage {
            onCategoryClicked: id => win.openCategory(id)
            onModuleClicked: id => win.openModule(id, true)
        }
    }
    Component {
        id: own_proxy
        ProxyPage {
            onCategoryClicked: id => win.openCategory(id)
            onModuleClicked: id => win.openModule(id, true)
        }
    }
    Component {
        id: own_media
        MediaPage {
            onCategoryClicked: id => win.openCategory(id)
            onModuleClicked: id => win.openModule(id, true)
        }
    }
    Component {
        id: own_folders
        FoldersPage {
            onCategoryClicked: id => win.openCategory(id)
            onModuleClicked: id => win.openModule(id, true)
        }
    }
    Component {
        id: own_webshortcuts
        WebShortcutsPage {
            onCategoryClicked: id => win.openCategory(id)
            onModuleClicked: id => win.openModule(id, true)
        }
    }
    Component {
        id: own_virtualkeyboard
        VirtualKeyboardPage {
            onCategoryClicked: id => win.openCategory(id)
            onModuleClicked: id => win.openModule(id, true)
        }
    }
    Component {
        id: own_remotedesktop
        RemoteDesktopPage {
            onCategoryClicked: id => win.openCategory(id)
            onModuleClicked: id => win.openModule(id, true)
        }
    }
    Component {
        id: own_feedback
        FeedbackPage {
            onCategoryClicked: id => win.openCategory(id)
            onModuleClicked: id => win.openModule(id, true)
        }
    }
    Component {
        id: own_kwinscripts
        KWinScriptsPage {
            onCategoryClicked: id => win.openCategory(id)
            onModuleClicked: id => win.openModule(id, true)
        }
    }
    Component {
        id: own_filetypes
        FileTypesPage {
            onCategoryClicked: id => win.openCategory(id)
            onModuleClicked: id => win.openModule(id, true)
        }
    }
    Component {
        id: own_windowrules
        WindowRulesPage {
            onCategoryClicked: id => win.openCategory(id)
            onModuleClicked: id => win.openModule(id, true)
        }
    }
    Component {
        id: own_region
        RegionPage {
            onCategoryClicked: id => win.openCategory(id)
            onModuleClicked: id => win.openModule(id, true)
        }
    }
    Component {
        id: own_behavior
        BehaviorPage {
            onCategoryClicked: id => win.openCategory(id)
            onModuleClicked: id => win.openModule(id, true)
        }
    }
    Component {
        id: own_windows
        WindowsPage {
            onCategoryClicked: id => win.openCategory(id)
            onModuleClicked: id => win.openModule(id, true)
        }
    }
    Component {
        id: own_screenedges
        ScreenEdgesPage {
            onCategoryClicked: id => win.openCategory(id)
            onModuleClicked: id => win.openModule(id, true)
        }
    }
    Component {
        id: own_search
        SearchSettingsPage {
            onCategoryClicked: id => win.openCategory(id)
            onModuleClicked: id => win.openModule(id, true)
        }
    }
    Component {
        id: own_session
        SessionPage {
            onCategoryClicked: id => win.openCategory(id)
            onModuleClicked: id => win.openModule(id, true)
        }
    }
    Component {
        id: own_updates
        UpdatesPage {
            onCategoryClicked: id => win.openCategory(id)
            onModuleClicked: id => win.openModule(id, true)
        }
    }
    Component {
        id: own_history
        HistoryPage {
            onCategoryClicked: id => win.openCategory(id)
            onModuleClicked: id => win.openModule(id, true)
        }
    }
    Component {
        id: own_sounds
        SoundThemePage {
            onCategoryClicked: id => win.openCategory(id)
            onModuleClicked: id => win.openModule(id, true)
        }
    }
    readonly property var ownPages: ({
        "@proxy": own_proxy,
        "@media": own_media,
        "@folders": own_folders,
        "@webshortcuts": own_webshortcuts,
        "@virtualkeyboard": own_virtualkeyboard,
        "@remotedesktop": own_remotedesktop,
        "@feedback": own_feedback,
        "@effects": own_effects,
        "@daynight": own_daynight,
        "@splash": own_splash,
        "@services": own_services,
        "@wallet": own_wallet,
        "@activities": own_activities,
        "@session": own_session,
        "@updates": own_updates,
        "@history": own_history,
        "@sounds": own_sounds,
        "@behavior": own_behavior,
        "@windows": own_windows,
        "@screenedges": own_screenedges,
        "@search": own_search,
        "@region": own_region,
        "@filetypes": own_filetypes,
        "@windowrules": own_windowrules,
        "@kwinscripts": own_kwinscripts,
        "@shortcuts": own_shortcuts,
        "@printers": own_printers,
        "@wallpaper": own_wallpaper,
        "@fonts": own_fonts,
        "@accessibility": own_accessibility,
        "@themes": own_themes,
        "@defaultapps": own_defaultapps,
        "@autostart": own_autostart,
        "@filesearch": own_filesearch,
        "@mouse": own_mouse,
        "@sound": own_sound,
        "@controller": own_controller,
        "@display": own_display,
        "@notifications": own_notifications,
        "@power": own_power,
        "@nightlight": own_nightlight,
        "@multitasking": own_multitasking,
        "@about": own_about,
        "@bluetooth": own_bluetooth,
        "@keyboard": own_keyboard,
        "@network": own_network,
        "@lockscreen": own_lockscreen,
        "@account": own_account,
        "@datetime": own_datetime
    })

    // ---- Leaving a page with unsaved changes ----------------------------
    QQC2.Dialog {
        id: unsaved
        anchors.centerIn: parent
        modal: true
        title: i18n("Apply the changes?")
        QQC2.Label {
            text: i18n("The settings on this page were changed but not applied yet.")
            wrapMode: Text.WordWrap
            width: Kirigami.Units.gridUnit * 20
        }
        footer: QQC2.DialogButtonBox {
            QQC2.Button {
                text: i18n("Apply")
                icon.name: "dialog-ok-apply"
                QQC2.DialogButtonBox.buttonRole: QQC2.DialogButtonBox.AcceptRole
            }
            QQC2.Button {
                text: i18n("Discard")
                icon.name: "edit-delete"
                QQC2.DialogButtonBox.buttonRole: QQC2.DialogButtonBox.DestructiveRole
                onClicked: unsaved.finish(false)
            }
            QQC2.Button {
                text: i18n("Cancel")
                QQC2.DialogButtonBox.buttonRole: QQC2.DialogButtonBox.RejectRole
            }
        }
        onAccepted: finish(true)
        onRejected: {
            // search text that triggered this goes back
            win.pending = null;
            sidebar.searchField.text = win.query;
        }
        function finish(apply) {
            if (apply) ModuleHost.save();
            else ModuleHost.reload();
            const fn = win.pending;
            win.pending = null;
            close();
            if (fn) fn();
        }
    }
}
