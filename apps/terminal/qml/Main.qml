/*
    The terminal window: tabs on top, below them
    the page of the current tab – a terminal or the settings. The window is
    see-through when the shared setting is on (WindowGlass).

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Effects
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import ReBreeze.Terminal
import ReBreeze.Ui
// as Native: its names must never hide the ones of ReBreeze.Ui
import ReBreeze.Ui.Native as Native

QQC2.ApplicationWindow {
    id: win

    width: Kirigami.Units.gridUnit * 48
    height: Kirigami.Units.gridUnit * 30
    minimumWidth: Kirigami.Units.gridUnit * 20
    minimumHeight: Kirigami.Units.gridUnit * 12
    visible: true
    title: currentPage ? currentPage.title : i18n("Terminal")

    // with the own title bar the app draws the frame (client side), as in
    // the Files app; set once at the start, then only by the switch below
    // (no binding: it has to differ from the setting for a moment)
    property bool ownFrame: false
    property int reframed: 0    // for the tests
    flags: ownFrame ? (Qt.Window | Qt.FramelessWindowHint) : Qt.Window
    // who draws the frame is settled when a window is shown, so a change
    // means hiding it for a moment
    Connections {
        target: Config
        function onChanged() {
            if (Config.ownTitleBar === win.ownFrame) return;
            const wasMaximized = win.maximized;
            win.visible = false;
            Qt.callLater(() => {
                Config.releaseWindow(win);
                win.ownFrame = Config.ownTitleBar;
                win.reframed++;
                if (wasMaximized) win.showMaximized();
                else win.showNormal();
                win.requestActivate();
                focusLater.restart();
            });
        }
    }
    readonly property bool maximized: visibility === Window.Maximized || visibility === Window.FullScreen
    function toggleMaximized() {
        if (maximized) showNormal();
        else showMaximized();
    }
    // its own frame is rounded like the others, filling the screen it is not
    readonly property int corners: ownFrame && !maximized ? Style.windowRadius : 0
    color: corners > 0 ? "transparent" : Style.windowBackground

    WindowGlass { id: glass; window: win; radius: win.corners }
    // the see-through layer under the window (tests)
    readonly property alias windowGlass: glass

    property int currentIndex: 0
    readonly property alias tabs: tabModel
    readonly property alias pages: pageRepeater
    // the page of the current tab (a TerminalPage or the SettingsPage)
    readonly property Item currentPage: {
        pageRepeater.count;
        const loader = pageRepeater.itemAt(currentIndex);
        return loader ? loader.item : null;
    }
    function pageAt(i) {
        const loader = pageRepeater.itemAt(i);
        return loader ? loader.item : null;
    }

    // ---- tabs ---------------------------------------------------------------
    ListModel {
        id: tabModel
    }
    property int nextId: 1

    // a terminal with the given program ("" = the default shell) in folder
    function newTab(program, folder, args) {
        tabModel.append({
            kind: "terminal",
            uid: nextId++,
            title: "",
            program: program || Config.effectiveShell,
            folder: folder || "",
            args: JSON.stringify(args || [])
        });
        activate(tabModel.count - 1);
    }
    // the settings: one tab, opened again if already there
    function openSettings() {
        for (let i = 0; i < tabModel.count; ++i) {
            if (tabModel.get(i).kind === "settings") {
                activate(i);
                return;
            }
        }
        tabModel.append({ kind: "settings", uid: nextId++, title: i18n("Settings"), program: "", folder: "", args: "[]" });
        activate(tabModel.count - 1);
    }
    function activate(i) {
        if (i < 0 || i >= tabModel.count) return;
        currentIndex = i;
        focusLater.restart();
    }
    Timer {
        id: focusLater
        interval: 0
        onTriggered: if (win.currentPage) win.currentPage.focusContent()
    }
    // closes a tab; asks first if a program runs in it (unless forced)
    function closeTab(i, force) {
        if (i < 0 || i >= tabModel.count) return;
        const page = pageAt(i);
        if (!force && Config.confirmClose && page && page.hasRunningProcess()) {
            askClose.tabUid = tabModel.get(i).uid;
            askClose.keepUid = -1;
            askClose.title = i18n("Close this tab?");
            askClose.text = i18n("“%1” is still running in it and will be ended.", page.view.foregroundProcess());
            askClose.open();
            return;
        }
        tabModel.remove(i);
        if (tabModel.count === 0) {
            win.quitting = true;
            win.close();
            return;
        }
        if (currentIndex >= tabModel.count || currentIndex > i) currentIndex = Math.max(0, currentIndex - 1);
        else if (currentIndex === i) currentIndex = Math.min(i, tabModel.count - 1);
        focusLater.restart();
    }
    function indexOfUid(uid) {
        for (let i = 0; i < tabModel.count; ++i)
            if (tabModel.get(i).uid === uid) return i;
        return -1;
    }
    // closes the other terminal tabs (the settings tab stays); asks first if a program runs in one
    function closeOtherTabs(keep, force) {
        const uid = tabModel.get(keep).uid;
        let running = 0;
        for (let i = 0; i < tabModel.count; ++i) {
            const page = pageAt(i);
            if (tabModel.get(i).uid !== uid && tabModel.get(i).kind === "terminal" && page && page.hasRunningProcess()) running++;
        }
        if (!force && Config.confirmClose && running > 0) {
            askClose.tabUid = -1;
            askClose.keepUid = uid;
            askClose.title = i18n("Close the other tabs?");
            askClose.text = i18np("A program is still running in one of them and will be ended.", "Programs are still running in %1 of them and will be ended.", running);
            askClose.open();
            return;
        }
        for (let i = tabModel.count - 1; i >= 0; --i)
            if (tabModel.get(i).uid !== uid && tabModel.get(i).kind === "terminal") tabModel.remove(i);
        const at = indexOfUid(uid);
        activate(at >= 0 ? at : 0);
    }
    function duplicateTab(i) {
        const t = tabModel.get(i);
        if (t.kind !== "terminal") return;
        const page = pageAt(i);
        newTab(t.program, page ? page.view.currentFolder() : t.folder, JSON.parse(t.args));
    }
    function moveTab(from, to) {
        tabModel.move(from, to, 1);
        if (currentIndex === from) currentIndex = to;
        else if (from < currentIndex && to >= currentIndex) currentIndex--;
        else if (from > currentIndex && to <= currentIndex) currentIndex++;
    }

    // ---- closing the window -----------------------------------------------
    property bool quitting: false
    readonly property alias closeQuestion: askClose
    readonly property alias tabStrip: strip
    onClosing: close => {
        if (quitting || !Config.confirmClose) return;
        let terminals = 0, running = false;
        for (let i = 0; i < tabModel.count; ++i) {
            if (tabModel.get(i).kind !== "terminal") continue;
            terminals++;
            const page = pageAt(i);
            if (page && page.hasRunningProcess()) running = true;
        }
        if (terminals > 1 || running) {
            close.accepted = false;
            askClose.tabUid = -1;
            askClose.keepUid = -1;
            askClose.title = i18n("Close all tabs?");
            askClose.text = running ? i18n("Programs are still running in this window and will be ended.")
                                    : i18np("%1 tab is open.", "%1 tabs are open.", terminals);
            askClose.open();
        }
    }
    ConfirmDialog {
        id: askClose
        objectName: "askClose"
        // what is asked: one tab (tabUid), all but one (keepUid) or the window (both -1)
        property int tabUid: -1
        property int keepUid: -1
        acceptText: keepUid >= 0 ? i18n("Close others") : tabUid < 0 ? i18n("Close all") : i18n("Close")
        acceptIcon: "window-close"
        destructive: true
        onAccepted: {
            if (keepUid >= 0) {
                const k = win.indexOfUid(keepUid);
                if (k >= 0) win.closeOtherTabs(k, true);
            } else if (tabUid < 0) {
                win.quitting = true;
                win.close();
            } else {
                const t = win.indexOfUid(tabUid);
                if (t >= 0) win.closeTab(t, true);
            }
        }
    }

    // ---- shortcuts ----------------------------------------------------------
    Shortcut { sequence: "Ctrl+Shift+T"; onActivated: win.newTab("", win.currentPage && win.currentPage.view ? win.currentPage.view.currentFolder() : "") }
    Shortcut { sequence: "Ctrl+Shift+N"; onActivated: win.newTab("", "") }
    Shortcut { sequence: "Ctrl+Shift+W"; onActivated: win.closeTab(win.currentIndex, false) }
    Shortcut { sequence: "Ctrl+Shift+D"; onActivated: win.duplicateTab(win.currentIndex) }
    Shortcut { sequences: ["Ctrl+Tab", "Ctrl+PgDown"]; onActivated: win.activate((win.currentIndex + 1) % tabModel.count) }
    Shortcut { sequences: ["Ctrl+Shift+Tab", "Ctrl+Backtab", "Ctrl+PgUp"]; onActivated: win.activate((win.currentIndex + tabModel.count - 1) % tabModel.count) }
    Shortcut { sequence: "Ctrl+,"; onActivated: win.openSettings() }
    Shortcut { sequences: ["Ctrl++", "Ctrl+="]; onActivated: Config.fontSize = Config.fontSize + 1 }
    Shortcut { sequence: "Ctrl+-"; onActivated: Config.fontSize = Config.fontSize - 1 }
    Shortcut { sequence: "Ctrl+0"; onActivated: Config.resetFontSize() }
    Shortcut {
        sequence: "Ctrl+Shift+C"
        enabled: !!(win.currentPage && win.currentPage.view)
        onActivated: win.currentPage.view.copy()
    }
    Shortcut {
        sequence: "Ctrl+Shift+V"
        enabled: !!(win.currentPage && win.currentPage.view)
        onActivated: win.currentPage.view.paste()
    }
    Shortcut {
        sequence: "Ctrl+Shift+A"
        enabled: !!(win.currentPage && win.currentPage.view)
        onActivated: win.currentPage.view.selectAll()
    }
    Shortcut {
        sequence: "Ctrl+Shift+F"
        enabled: !!(win.currentPage && win.currentPage.view)
        onActivated: win.currentPage.openFind()
    }
    Shortcut {
        sequence: "Ctrl+Shift+K"
        enabled: !!(win.currentPage && win.currentPage.view)
        onActivated: win.currentPage.view.clear()
    }
    Repeater {
        model: 9
        Item {
            required property int index
            Shortcut {
                sequence: "Ctrl+Alt+" + (index + 1)
                onActivated: win.activate(index === 8 ? tabModel.count - 1 : index)
            }
        }
    }

    // ---- layout -------------------------------------------------------------
    // what the corners of the own frame cut off
    Rectangle {
        id: shape
        anchors.fill: parent
        radius: win.corners
        visible: false
        layer.enabled: win.corners > 0
    }
    Item {
        id: body
        anchors.fill: parent
        layer.enabled: win.corners > 0
        layer.effect: MultiEffect {
            maskEnabled: true
            maskSource: shape
            maskThresholdMin: 0.5
            maskSpreadAtMin: 1.0
        }

    ColumnLayout {
        anchors.fill: parent
        spacing: 0

        TabStrip {
            id: strip
            Layout.fillWidth: true
            model: tabModel
            pages: pageRepeater
            window: win
            titleBar: win.ownFrame
            currentIndex: win.currentIndex
            // a tab: its title, the terminal's or the settings' icon, the
            // terminal's colour below the active tab
            tabInfo: (index, model, page) => ({
                title: model.title,
                icon: model.kind === "settings" ? "configure" : "utilities-terminal",
                surface: page && page.item ? page.item.surfaceColor : Style.raised
            })
            newText: i18n("New tab")
            newShortcut: "Ctrl+Shift+T"
            closeShortcut: "Ctrl+Shift+W"
            // ⌄: the shells to start (the system's default marked, the one a
            // new tab starts in bold), then the settings
            moreText: i18n("Open a shell or the settings")
            moreEntries: () => {
                const entries = Config.shells.map(s => ({ id: "shell:" + s.value, icon: "utilities-terminal",
                                                           text: s.value === Config.loginShell ? i18nc("shell name (default)", "%1 (default)", s.text) : s.text,
                                                           bold: s.value === Config.effectiveShell }));
                entries.push({ separator: true });
                entries.push({ id: "settings", text: i18n("Settings"), icon: "configure", shortcut: "Ctrl+," });
                return entries;
            }
            onMoreTriggered: id => {
                if (id === "settings") win.openSettings();
                else if (id.startsWith("shell:")) win.newTab(id.substring(6), "");
            }
            onActivated: i => win.activate(i)
            onCloseRequested: i => win.closeTab(i, false)
            onNewRequested: win.newTab("", "")
            onMoveRequested: (from, to) => win.moveTab(from, to)
            onTabMenuRequested: (i, item, x, y) => {
                tabMenu.tabIndex = i;
                const terminal = tabModel.get(i).kind === "terminal";
                tabMenu.popup(item, x, y, [
                    { id: "duplicate", text: i18n("Duplicate tab"), icon: "tab-duplicate", enabled: terminal, shortcut: "Ctrl+Shift+D" },
                    { separator: true },
                    { id: "closeOthers", text: i18n("Close other tabs"), icon: "tab-close-other", enabled: tabModel.count > 1 },
                    { id: "close", text: i18n("Close tab"), icon: "tab-close", shortcut: "Ctrl+Shift+W" }
                ]);
            }
        }

        // the pages, one per tab; only the current one is shown
        Item {
            id: pageArea
            Layout.fillWidth: true
            Layout.fillHeight: true

            Repeater {
                id: pageRepeater
                model: tabModel
                delegate: Loader {
                    id: pageLoader
                    required property int index
                    required property string kind
                    required property string program
                    required property string folder
                    required property string args
                    anchors.fill: parent
                    visible: index === win.currentIndex
                    sourceComponent: kind === "settings" ? settingsComponent : terminalComponent

                    Component {
                        id: terminalComponent
                        TerminalPage {
                            program: pageLoader.program
                            folder: pageLoader.folder
                            arguments: JSON.parse(pageLoader.args)
                            onTitleChanged: tabModel.setProperty(pageLoader.index, "title", title)
                            onCloseRequested: win.closeTab(pageLoader.index, true)
                            onNewTabRequested: (program, folder) => win.newTab(program, folder)
                            onSettingsRequested: win.openSettings()
                        }
                    }
                    Component {
                        id: settingsComponent
                        SettingsPage {}
                    }
                }
            }
        }
    }

    }

    // ---- own frame: resizing at the edges and a thin outline ----------------
    Repeater {
        model: win.ownFrame && !win.maximized ? [
            { e: Qt.LeftEdge, c: Qt.SizeHorCursor }, { e: Qt.RightEdge, c: Qt.SizeHorCursor },
            { e: Qt.TopEdge, c: Qt.SizeVerCursor }, { e: Qt.BottomEdge, c: Qt.SizeVerCursor },
            { e: Qt.TopEdge | Qt.LeftEdge, c: Qt.SizeFDiagCursor }, { e: Qt.BottomEdge | Qt.RightEdge, c: Qt.SizeFDiagCursor },
            { e: Qt.TopEdge | Qt.RightEdge, c: Qt.SizeBDiagCursor }, { e: Qt.BottomEdge | Qt.LeftEdge, c: Qt.SizeBDiagCursor }] : []
        delegate: MouseArea {
            required property var modelData
            readonly property int edge: modelData.e
            readonly property int grip: 5
            readonly property int corner: 14
            z: 100
            x: (edge & Qt.RightEdge) ? win.width - (edge & (Qt.TopEdge | Qt.BottomEdge) ? corner : grip) : 0
            y: (edge & Qt.BottomEdge) ? win.height - (edge & (Qt.LeftEdge | Qt.RightEdge) ? corner : grip) : 0
            width: (edge & (Qt.LeftEdge | Qt.RightEdge)) ? ((edge & (Qt.TopEdge | Qt.BottomEdge)) ? corner : grip) : win.width
            height: (edge & (Qt.TopEdge | Qt.BottomEdge)) ? ((edge & (Qt.LeftEdge | Qt.RightEdge)) ? corner : grip) : win.height
            parent: win.contentItem
            cursorShape: modelData.c
            hoverEnabled: true
            onPressed: win.startSystemResize(edge)
        }
    }
    Rectangle {
        parent: win.contentItem
        anchors.fill: parent
        z: 99
        visible: win.ownFrame && !win.maximized
        color: "transparent"
        border.color: Style.separator
        radius: win.corners
    }

    Native.NativeMenu {
        id: tabMenu
        property int tabIndex: -1
        onTriggered: id => {
            if (id === "duplicate") win.duplicateTab(tabIndex);
            else if (id === "closeOthers") win.closeOtherTabs(tabIndex, false);
            else if (id === "close") win.closeTab(tabIndex, false);
        }
    }

    Component.onCompleted: {
        ownFrame = Config.ownTitleBar;
        // -e command: that command, else the default shell
        if (startCommand.length > 0) newTab(startCommand[0], startFolder, startCommand.slice(1));
        else newTab("", startFolder);
    }
}
