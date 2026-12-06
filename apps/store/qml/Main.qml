/*
    Main window: navigation with the categories and the running jobs on
    the left, the page on the rounded surface on the right (like the
    Windows 11 Store). Pages: home, browse (a category or a search), one
    app, installed apps, updates. Back with Alt+Left or the mouse button.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import ReBreeze.Ui
import ReBreeze.Store

QQC2.ApplicationWindow {
    id: win

    width: Kirigami.Units.gridUnit * 64
    height: Kirigami.Units.gridUnit * 42
    minimumWidth: Kirigami.Units.gridUnit * 40
    minimumHeight: Kirigami.Units.gridUnit * 26
    visible: true
    title: i18n("Store")
    color: Style.window

    // where we are: page "home", "browse", "app", "installed", "updates"
    property string page: "home"
    property string category: ""
    property string query: ""
    property string appId: ""
    property var history: []
    property int direction: 1

    readonly property string pageKey: page + "|" + category + "|" + appId + "|" + (page === "browse" ? query : "")

    function here() { return { page: page, category: category, appId: appId, query: query }; }
    function go(state, remember) {
        if (remember !== false && pageKey !== state.page + "|" + (state.category || "") + "|" + (state.appId || "") + "|" + (state.page === "browse" ? (state.query || "") : "")) {
            history = history.concat([here()]);
        }
        direction = 1;
        category = state.category || "";
        appId = state.appId || "";
        query = state.query || "";
        page = state.page;
        if (state.page !== "browse" || query === "") sidebar.searchField.text = query;
    }
    function back() {
        if (history.length === 0) return;
        const s = history[history.length - 1];
        history = history.slice(0, -1);
        direction = -1;
        category = s.category; appId = s.appId; query = s.query;
        page = s.page;
        sidebar.searchField.text = s.page === "browse" ? s.query : "";
    }
    function openApp(id) { go({ page: "app", appId: id }); }
    function openCategory(id) { go({ page: "browse", category: id }); }
    // from the command line or a second start: "updates" or an app id
    function showPage(p) {
        if (p === "" || p === undefined) return;
        if (p === "updates" || p === "installed" || p === "home") go({ page: p });
        else openApp(p);
    }
    function categoryName(id) {
        const list = Store.categories();
        for (const c of list) if (c.id === id) return c.name;
        return "";
    }
    function confirmRemove(id) {
        removeDialog.appId = id;
        removeDialog.open();
    }

    Component.onCompleted: {
        if (startPage !== "") {
            if (Store.loading) pendingStart.target = Store;
            else showPage(startPage);
        }
    }
    Connections {
        id: pendingStart
        target: null
        function onLoadingChanged() {
            if (!Store.loading) { win.showPage(startPage); pendingStart.target = null; }
        }
    }

    Shortcut { sequences: ["Alt+Left", StandardKey.Back]; onActivated: win.back() }
    Shortcut { sequences: [StandardKey.Find]; onActivated: { sidebar.searchField.forceActiveFocus(); sidebar.searchField.selectAll(); } }
    MouseArea {
        anchors.fill: parent
        acceptedButtons: Qt.BackButton
        onClicked: win.back()
    }

    RowLayout {
        anchors.fill: parent
        spacing: 0

        Sidebar {
            id: sidebar
            current: win.page === "browse" ? (win.query !== "" ? "" : "cat:" + win.category) : win.page
            Layout.preferredWidth: Style.sidebarWidth
            Layout.maximumWidth: Style.sidebarWidth
            Layout.fillHeight: true
            Layout.topMargin: Kirigami.Units.smallSpacing
            onNavigate: id => {
                if (id.startsWith("cat:")) win.openCategory(id.substring(4));
                else win.go({ page: id });
            }
            onSearchChanged: text => {
                const q = text.trim();
                if (q === "") {
                    if (win.page === "browse" && win.query !== "") win.back();
                    return;
                }
                if (win.page === "browse" && win.query !== "") { win.query = q; return; }
                win.go({ page: "browse", query: q });
            }
        }

        ContentSurface {
            Layout.topMargin: Kirigami.Units.smallSpacing

            // the catalogue is read the first time (a few seconds)
            ColumnLayout {
                anchors.centerIn: parent
                visible: Store.loading
                spacing: Kirigami.Units.largeSpacing
                QQC2.BusyIndicator {
                    running: Store.loading
                    Layout.alignment: Qt.AlignHCenter
                }
                QQC2.Label {
                    text: i18n("Reading the app catalogue…")
                    color: Style.subText
                    Layout.alignment: Qt.AlignHCenter
                }
            }

            Loader {
                id: pageLoader
                objectName: "pageLoader"
                anchors.fill: parent
                clip: true
                active: !Store.loading
                sourceComponent: win.page === "browse" ? browsePage
                    : win.page === "app" ? appPage
                    : win.page === "installed" ? installedPage
                    : win.page === "updates" ? updatesPage : homePage

                // a new page rises in, going back it comes from the left
                transform: Translate { id: shift }
                ParallelAnimation {
                    id: enter
                    NumberAnimation { target: pageLoader; property: "opacity"; from: 0; to: 1; duration: Style.animDuration; easing.type: Easing.OutCubic }
                    NumberAnimation { target: shift; property: "x"; to: 0; duration: Style.animDuration; easing.type: Easing.OutCubic }
                    NumberAnimation { target: shift; property: "y"; to: 0; duration: Style.animDuration; easing.type: Easing.OutCubic }
                }
                Connections {
                    target: win
                    function onPageKeyChanged() {
                        if (win.page === "browse" && win.query !== "" && pageLoader.item && pageLoader.item.isSearch) return;
                        shift.x = win.direction < 0 ? -Kirigami.Units.gridUnit * 1.5 : 0;
                        shift.y = win.direction < 0 ? 0 : Kirigami.Units.gridUnit;
                        enter.restart();
                    }
                }
            }
        }
    }

    Component { id: homePage; HomePage { onOpenApp: id => win.openApp(id); onOpenCategory: id => win.openCategory(id) } }
    Component { id: browsePage; BrowsePage { category: win.category; query: win.query; title: win.categoryName(win.category); onOpenApp: id => win.openApp(id) } }
    Component { id: appPage; AppPage { appId: win.appId; onBack: win.back(); onRemoveRequested: win.confirmRemove(appId); onOpenCategory: id => win.openCategory(id) } }
    Component { id: installedPage; InstalledPage { onOpenApp: id => win.openApp(id); onRemoveRequested: id => win.confirmRemove(id) } }
    Component { id: updatesPage; UpdatesPage { onOpenApp: id => win.openApp(id) } }

    // ---- messages at the bottom ------------------------------------------
    Rectangle {
        id: toast
        property bool error: false
        property alias text: toastLabel.text
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.horizontalCenterOffset: Style.sidebarWidth / 2
        y: shown ? parent.height - height - Kirigami.Units.gridUnit : parent.height + Kirigami.Units.gridUnit
        property bool shown: false
        width: Math.min(toastRow.implicitWidth + Kirigami.Units.gridUnit * 1.6, win.width - Style.sidebarWidth - Kirigami.Units.gridUnit * 4)
        height: toastRow.implicitHeight + Kirigami.Units.largeSpacing * 2
        radius: Style.radius
        color: Qt.tint(Style.window, toast.error ? Style.alpha(Style.negative, 0.18) : Style.alpha(Style.accent, 0.14))
        border.color: toast.error ? Style.alpha(Style.negative, 0.5) : Style.cardBorder
        Behavior on y { NumberAnimation { duration: Style.animDuration; easing.type: Easing.OutCubic } }
        RowLayout {
            id: toastRow
            anchors.centerIn: parent
            width: parent.width - Kirigami.Units.gridUnit * 1.6
            spacing: Kirigami.Units.largeSpacing
            Kirigami.Icon {
                source: toast.error ? "dialog-error" : "dialog-positive"
                Layout.preferredWidth: Kirigami.Units.iconSizes.small
                Layout.preferredHeight: Kirigami.Units.iconSizes.small
            }
            QQC2.Label {
                id: toastLabel
                wrapMode: Text.Wrap
                Layout.fillWidth: true
                Layout.maximumWidth: Kirigami.Units.gridUnit * 30
            }
        }
        Timer {
            id: toastTimer
            interval: toast.error ? 9000 : 4000
            onTriggered: toast.shown = false
        }
        TapHandler { onTapped: toast.shown = false }
    }
    Connections {
        target: Store
        function onMessage(text, error) {
            toast.text = text;
            toast.error = error;
            toast.shown = true;
            toastTimer.restart();
        }
    }

    // ---- asking before an app is removed ----------------------------------
    QQC2.Dialog {
        id: removeDialog
        property string appId
        readonly property var info: appId !== "" ? Store.app(appId) : ({})
        anchors.centerIn: parent
        modal: true
        title: i18n("Remove %1?", info.name || "")
        QQC2.Label {
            text: i18n("The app is removed from this computer. Your own files stay.")
            wrapMode: Text.Wrap
            width: Kirigami.Units.gridUnit * 20
        }
        footer: QQC2.DialogButtonBox {
            QQC2.Button {
                text: i18n("Remove")
                icon.name: "edit-delete"
                QQC2.DialogButtonBox.buttonRole: QQC2.DialogButtonBox.AcceptRole
            }
            QQC2.Button {
                text: i18n("Cancel")
                QQC2.DialogButtonBox.buttonRole: QQC2.DialogButtonBox.RejectRole
            }
        }
        onAccepted: Store.remove(appId)
    }
}
