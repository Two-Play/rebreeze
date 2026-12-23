/*
    The page of a terminal tab: the terminal in the colours of the chosen
    scheme, a slim scroll bar, the find bar and the context menu.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import QtQuick.Controls as QQC2
import org.kde.kirigami as Kirigami
import ReBreeze.Terminal
import ReBreeze.Ui
import ReBreeze.Ui.Native as Native

Rectangle {
    id: page

    property string program
    property var arguments: []
    property string folder
    readonly property alias view: term
    readonly property alias findBar: findBar
    readonly property alias contextMenu: contextMenu
    readonly property string title: term.title
    // the program ended with an error: the tab stays until a key is pressed
    property bool ended: false
    signal closeRequested()
    signal newTabRequested(string program, string folder)
    signal settingsRequested()

    // the scheme's colours; "Like the window" takes the window's surfaces
    readonly property var scheme: Config.scheme(Config.colorScheme, Style.dark)
    readonly property color schemeBackground: scheme.automatic ? (Style.dark ? Style.content : Qt.tint(Style.window, Qt.rgba(1, 1, 1, 0.7))) : scheme.background
    readonly property real backgroundOpacity: Style.glass ? Config.backgroundOpacity : 1
    readonly property color surfaceColor: Qt.rgba(schemeBackground.r, schemeBackground.g, schemeBackground.b, backgroundOpacity)

    color: surfaceColor

    function focusContent() { term.forceActiveFocus(); }
    function hasRunningProcess() { return term.running && term.hasRunningProcess(); }
    function openFind() {
        findBar.open();
    }

    TerminalView {
        id: term
        objectName: "terminal"
        anchors.fill: parent
        anchors.rightMargin: scrollBar.width / 2
        program: page.program
        arguments: page.arguments
        workingDirectory: page.folder
        padding: Kirigami.Units.smallSpacing * 2
        fontFamily: Config.fontFamily
        fontPointSize: Config.fontSize
        background: page.schemeBackground
        backgroundOpacity: 0 // the page paints the background (with the tab)
        foreground: page.scheme.automatic ? Style.text : page.scheme.foreground
        cursorColor: page.scheme.automatic ? Style.accent : page.scheme.cursor
        selectionColor: page.scheme.automatic ? Style.alpha(Style.accent, Style.dark ? 0.4 : 0.3) : page.scheme.selection
        matchColor: Style.neutral
        colors: page.scheme.palette
        cursorShape: Config.cursorShape
        cursorBlink: Config.cursorBlink
        scrollbackLines: Config.scrollbackLines
        copyOnSelect: Config.copyOnSelect
        focus: true
        Accessible.role: Accessible.Terminal
        Accessible.name: page.title !== "" ? page.title : i18n("Terminal")

        Component.onCompleted: start()
        onFinished: code => {
            // closes unless the program could not start (127) or was killed by a signal
            if (code !== 127 && code <= 128) {
                page.closeRequested();
            } else {
                page.ended = true;
                showOutput("\r\n\x1b[2m" + i18n("[The program ended with code %1. Press Enter to close the tab.]", code) + "\x1b[0m");
            }
        }
        onZoomRequested: step => Config.fontSize = Config.fontSize + step
        onContextMenuRequested: (x, y) => page.openContextMenu(x, y)
        Keys.onPressed: event => {
            if (page.ended && (event.key === Qt.Key_Return || event.key === Qt.Key_Enter || event.key === Qt.Key_Escape)) {
                event.accepted = true;
                page.closeRequested();
            }
        }
    }

    // the scroll bar of the scrollback
    QQC2.ScrollBar {
        id: scrollBar
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.bottom: parent.bottom
        orientation: Qt.Vertical
        visible: !term.altScreen && term.historySize > 0
        readonly property real total: term.historySize + term.rows
        size: term.rows / Math.max(total, 1)
        position: (term.historySize - term.scrollOffset) / Math.max(total, 1)
        onPositionChanged: if (pressed) term.scrollOffset = Math.round(term.historySize - position * total)
        policy: QQC2.ScrollBar.AsNeeded
    }

    FindBar {
        id: findBar
        anchors.top: parent.top
        anchors.right: parent.right
        anchors.topMargin: Kirigami.Units.smallSpacing * 2
        anchors.rightMargin: Kirigami.Units.gridUnit
        view: term
        onClosed: term.forceActiveFocus()
    }

    // ---- context menu ----------------------------------------------------
    function openContextMenu(x, y) {
        const shells = Config.shells.map(s => ({ id: "shell:" + s.value, icon: "utilities-terminal",
                                                 text: s.value === Config.loginShell ? i18nc("shell name (default)", "%1 (default)", s.text) : s.text }));
        contextMenu.popup(term, x, y, [
            { id: "copy", text: i18n("Copy"), icon: "edit-copy", enabled: term.hasSelection, shortcut: "Ctrl+Shift+C" },
            { id: "paste", text: i18n("Paste"), icon: "edit-paste", shortcut: "Ctrl+Shift+V" },
            { id: "selectAll", text: i18n("Select all"), icon: "edit-select-all", shortcut: "Ctrl+Shift+A" },
            { separator: true },
            { id: "find", text: i18n("Find…"), icon: "edit-find", shortcut: "Ctrl+Shift+F" },
            { id: "clear", text: i18n("Clear"), icon: "edit-clear-history", shortcut: "Ctrl+Shift+K" },
            { separator: true },
            { id: "newTab", text: i18n("New tab here"), icon: "tab-new", shortcut: "Ctrl+Shift+T" },
            { text: i18n("New tab with"), icon: "utilities-terminal", items: shells },
            { separator: true },
            { id: "settings", text: i18n("Settings"), icon: "configure", shortcut: "Ctrl+," }
        ]);
    }
    Native.NativeMenu {
        id: contextMenu
        onTriggered: id => {
            if (id === "copy") term.copy();
            else if (id === "paste") term.paste();
            else if (id === "selectAll") term.selectAll();
            else if (id === "find") page.openFind();
            else if (id === "clear") term.clear();
            else if (id === "newTab") page.newTabRequested("", term.currentFolder());
            else if (id === "settings") page.settingsRequested();
            else if (id.startsWith("shell:")) page.newTabRequested(id.substring(6), term.currentFolder());
        }
    }
}
