/*
    One note on the desktop: a small window without the system's frame,
    in the note's colour. A bar at the top (new note, on top, the menu,
    close; drag it to move, double-click it to roll the note up to the
    bar), the text, and the format buttons while the note is active.

    Its place and size are remembered: KWin reports them (see desktop.h),
    the window reports its size itself.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Dialogs
import QtQuick.Layouts
import QtQuick.Window
import org.kde.kirigami as Kirigami
import ReBreeze.Notes
import ReBreeze.Ui
import ReBreeze.Ui.Native as Native
import "colors.js" as Colors

Window {
    id: win

    // from the model (NoteStore's roles)
    required property string noteId
    required property string noteColor
    required property string noteTitle
    required property int noteX
    required property int noteY
    required property int noteWidth
    required property int noteHeight
    required property bool collapsed
    required property bool above
    required property bool pinned

    property var app

    readonly property bool dark: Style.dark
    readonly property color ink: Colors.text(dark)
    readonly property int barHeight: Math.round(Kirigami.Units.gridUnit * 1.9)
    readonly property alias editor: editor
    readonly property alias textEdit: edit
    readonly property alias formatBar: formatBar
    readonly property alias menu: menu
    readonly property alias linkPopup: linkPopup

    // KWin has placed the window: it may carry its real title now
    property bool tracked: !Desktop.tracked
    title: tracked ? (noteTitle !== "" ? noteTitle : i18n("Note")) : Desktop.tag(noteId, noteX, noteY, above)

    flags: Qt.Window | Qt.FramelessWindowHint
    color: "transparent"
    minimumWidth: Kirigami.Units.gridUnit * 9
    minimumHeight: barHeight

    function bringUp() {
        Desktop.activate(win, noteId);
    }
    function focusText() {
        bringUp();
        edit.forceActiveFocus();
        edit.cursorPosition = edit.length;
    }
    function toggleCollapsed() {
        editor.save();
        Notes.setCollapsed(noteId, !collapsed);
    }
    // off the desktop; it stays in the overview
    function closeNote() {
        editor.save();
        Notes.setOpen(noteId, false);
    }

    onCollapsedChanged: resizeInPlace(collapsed ? barHeight : Math.max(noteHeight, barHeight * 3))

    // KWin keeps the centre of a window that resizes itself: the place it
    // had is kept here and given back to it (anchor)
    property var anchor: null
    function resizeInPlace(h) {
        const s = Desktop.windowState(noteId);
        if (Desktop.wayland && tracked && s.x !== undefined) {
            anchor = { x: s.x, y: s.y };
            anchorTimer.restart();
        }
        height = h;
    }
    Timer {
        id: anchorTimer
        interval: 1500
        onTriggered: win.anchor = null
    }
    onAboveChanged: Desktop.setAbove(win, noteId, above)
    onClosing: closeNote()

    // ---- remembering the place and the size ------------------------------------------------
    Timer {
        id: sizeTimer
        interval: 400
        onTriggered: {
            if (win.collapsed) Notes.setSize(win.noteId, win.width, win.noteHeight);
            else Notes.setSize(win.noteId, win.width, win.height);
        }
    }
    onWidthChanged: if (visible) sizeTimer.restart()
    onHeightChanged: if (visible) sizeTimer.restart()
    // X11: Qt knows the place itself
    onXChanged: if (visible && !Desktop.wayland) posTimer.restart()
    onYChanged: if (visible && !Desktop.wayland) posTimer.restart()
    Timer {
        id: posTimer
        interval: 400
        onTriggered: Notes.setPosition(win.noteId, win.x, win.y)
    }
    Connections {
        target: Desktop
        function onWindowTracked(id) {
            if (id !== win.noteId) return;
            win.tracked = true;
            // "on top" chosen before KWin knew the window
            if (win.above) Desktop.setAbove(win, win.noteId, true);
        }
        function onWindowMoved(id, x, y, w, h) {
            if (id !== win.noteId) return;
            if (win.anchor && (x !== win.anchor.x || y !== win.anchor.y)) {
                Desktop.setGeometry(id, win.anchor.x, win.anchor.y, win.width, win.height);
                return;
            }
            Notes.setPosition(id, x, y);
        }
    }
    // without an answer from KWin the window takes its title anyway
    Timer {
        interval: 3000
        running: !win.tracked
        onTriggered: win.tracked = true
    }

    // ---- keys ------------------------------------------------------------------------------
    Shortcut { sequences: [StandardKey.Bold]; onActivated: editor.toggleBold() }
    Shortcut { sequences: [StandardKey.Italic]; onActivated: editor.toggleItalic() }
    Shortcut { sequences: [StandardKey.Underline]; onActivated: editor.toggleUnderline() }
    Shortcut { sequence: "Ctrl+Shift+X"; onActivated: editor.toggleStrike() }
    Shortcut { sequence: "Ctrl+Shift+L"; onActivated: editor.setList("bullet") }
    Shortcut { sequence: "Ctrl+Shift+O"; onActivated: editor.setList("number") }
    Shortcut { sequence: "Ctrl+Shift+T"; onActivated: editor.setList("check") }
    Shortcut { sequence: "Ctrl+K"; onActivated: linkPopup.openFor(editor.link) }
    Shortcut { sequence: "Ctrl+Y"; onActivated: edit.redo() }
    Shortcut { sequences: [StandardKey.New]; onActivated: win.app.newNote(win.noteId) }
    Shortcut { sequences: [StandardKey.Close]; onActivated: win.closeNote() }
    Shortcut { sequence: "Ctrl+Shift+F"; onActivated: win.app.hub.bringUp() }

    NoteEditor {
        id: editor
        store: Notes
        noteId: win.noteId
        textItem: edit
        linkColor: Colors.link(win.dark)
        imageWidth: Math.max(80, Math.min(win.width, 420) - edit.leftPadding - edit.rightPadding - 8)
    }

    Rectangle {
        id: paper
        objectName: "paper"
        anchors.fill: parent
        radius: Style.radius + 2
        color: Colors.background(win.noteColor, win.dark)
        border.color: Colors.border(win.dark)
        Behavior on color { ColorAnimation { duration: Style.animDuration } }
        clip: true

        ColumnLayout {
            anchors.fill: parent
            anchors.margins: 1
            spacing: 0

            // ---- the bar -----------------------------------------------------------------
            Rectangle {
                id: bar
                objectName: "bar"
                Layout.fillWidth: true
                Layout.preferredHeight: win.barHeight - 1
                color: Colors.bar(win.noteColor, win.dark)
                topLeftRadius: Style.radius + 1
                topRightRadius: Style.radius + 1
                bottomLeftRadius: win.collapsed ? Style.radius + 1 : 0
                bottomRightRadius: win.collapsed ? Style.radius + 1 : 0

                DragHandler {
                    target: null
                    onActiveChanged: if (active) win.startSystemMove()
                }
                TapHandler {
                    onDoubleTapped: win.toggleCollapsed()
                    onTapped: win.bringUp()
                }

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: Kirigami.Units.smallSpacing
                    anchors.rightMargin: Kirigami.Units.smallSpacing
                    spacing: 1

                    NoteButton {
                        objectName: "newButton"
                        iconName: "list-add"
                        label: i18n("New note")
                        tint: win.ink
                        onClicked: win.app.newNote(win.noteId)
                    }
                    QQC2.Label {
                        objectName: "barTitle"
                        Layout.fillWidth: true
                        Layout.leftMargin: Kirigami.Units.smallSpacing
                        text: win.collapsed ? (win.noteTitle !== "" ? win.noteTitle : i18n("Note")) : ""
                        textFormat: Text.PlainText
                        color: win.ink
                        font.weight: Font.DemiBold
                        elide: Text.ElideRight
                    }
                    NoteButton {
                        objectName: "aboveButton"
                        iconName: "window-pin"
                        label: win.above ? i18n("Stop keeping on top") : i18n("Keep on top")
                        tint: win.ink
                        checked: win.above
                        onClicked: Notes.setAbove(win.noteId, !win.above)
                    }
                    NoteButton {
                        id: menuButton
                        objectName: "menuButton"
                        iconName: "overflow-menu"
                        label: i18n("More")
                        tint: win.ink
                        onClicked: menu.toggle(menuButton, 0, menuButton.height, win.menuEntries())
                    }
                    NoteButton {
                        objectName: "closeButton"
                        iconName: "window-close"
                        label: i18n("Close note (it stays in the overview)")
                        tint: win.ink
                        onClicked: win.closeNote()
                    }
                }
            }

            // ---- the text ----------------------------------------------------------------
            Flickable {
                id: flick
                objectName: "flick"
                Layout.fillWidth: true
                Layout.fillHeight: true
                visible: !win.collapsed
                clip: true
                contentWidth: width
                contentHeight: edit.implicitHeight
                boundsBehavior: Flickable.StopAtBounds
                QQC2.ScrollBar.vertical: QQC2.ScrollBar { policy: flick.contentHeight > flick.height ? QQC2.ScrollBar.AsNeeded : QQC2.ScrollBar.AlwaysOff }

                function ensureVisible(r) {
                    if (contentY >= r.y) contentY = r.y;
                    else if (contentY + height <= r.y + r.height) contentY = r.y + r.height - height;
                }

                TextEdit {
                    id: edit
                    objectName: "textEdit"
                    width: flick.width
                    height: Math.max(implicitHeight, flick.height)
                    textFormat: TextEdit.RichText
                    // pictures are named relative to the notes folder
                    baseUrl: Notes.folderUrl
                    wrapMode: TextEdit.Wrap
                    color: win.ink
                    selectionColor: Style.alpha(Colors.dot(win.noteColor), win.dark ? 0.55 : 0.45)
                    selectedTextColor: win.ink
                    selectByMouse: true
                    persistentSelection: true
                    font.pointSize: Kirigami.Theme.defaultFont.pointSize * Settings.textScale / 100
                    leftPadding: Kirigami.Units.largeSpacing
                    rightPadding: Kirigami.Units.largeSpacing
                    topPadding: Kirigami.Units.smallSpacing
                    bottomPadding: Kirigami.Units.largeSpacing
                    onCursorRectangleChanged: flick.ensureVisible(cursorRectangle)
                    Accessible.name: win.noteTitle !== "" ? win.noteTitle : i18n("Note")

                    Keys.onPressed: event => {
                        const mods = event.modifiers & (Qt.ShiftModifier | Qt.ControlModifier | Qt.AltModifier | Qt.MetaModifier);
                        if ((event.key === Qt.Key_Return || event.key === Qt.Key_Enter) && mods === Qt.ControlModifier) {
                            editor.toggleCheck();
                            event.accepted = true;
                        } else if ((event.key === Qt.Key_Return || event.key === Qt.Key_Enter) && mods === 0) {
                            event.accepted = editor.handleReturn();
                        } else if (event.key === Qt.Key_Space && mods === 0) {
                            event.accepted = editor.handleSpace();
                        } else if (event.key === Qt.Key_Tab && mods === 0) {
                            event.accepted = editor.handleTab(false);
                        } else if (event.key === Qt.Key_Backtab) {
                            event.accepted = editor.handleTab(true);
                        } else if (event.matches(StandardKey.Paste)) {
                            event.accepted = editor.paste();
                        }
                    }

                    QQC2.Label {
                        objectName: "placeholder"
                        x: edit.leftPadding
                        y: edit.topPadding
                        visible: edit.length === 0 && !edit.preeditText
                        text: i18n("Write something…")
                        color: Colors.subText(win.dark)
                        font: edit.font
                    }
                }

                DropArea {
                    anchors.fill: parent
                    onDropped: drop => {
                        const pos = edit.positionAt(drop.x, drop.y + flick.contentY);
                        if (drop.hasUrls) {
                            for (const u of drop.urls) editor.insertFile(u, pos);
                            drop.accept(Qt.CopyAction);
                        } else if (drop.hasText) {
                            editor.insertText(drop.text, pos);
                            drop.accept(Qt.CopyAction);
                        }
                    }
                }
            }

            // ---- formats -------------------------------------------------------------------
            RowLayout {
                id: formatBar
                objectName: "formatBar"
                Layout.fillWidth: true
                Layout.leftMargin: Kirigami.Units.smallSpacing
                Layout.rightMargin: Kirigami.Units.smallSpacing + grip.width
                Layout.bottomMargin: Kirigami.Units.smallSpacing
                spacing: 1
                visible: !win.collapsed && (win.active || edit.activeFocus)

                NoteButton { objectName: "boldButton"; iconName: "format-text-bold"; label: i18n("Bold (Ctrl+B)"); tint: win.ink; checked: editor.bold; onClicked: editor.toggleBold() }
                NoteButton { objectName: "italicButton"; iconName: "format-text-italic"; label: i18n("Italic (Ctrl+I)"); tint: win.ink; checked: editor.italic; onClicked: editor.toggleItalic() }
                NoteButton { objectName: "underlineButton"; iconName: "format-text-underline"; label: i18n("Underline (Ctrl+U)"); tint: win.ink; checked: editor.underline; onClicked: editor.toggleUnderline() }
                NoteButton { objectName: "strikeButton"; iconName: "format-text-strikethrough"; label: i18n("Strike out (Ctrl+Shift+X)"); tint: win.ink; checked: editor.strike; onClicked: editor.toggleStrike() }
                Rectangle { Layout.preferredWidth: 1; Layout.preferredHeight: Kirigami.Units.gridUnit; color: Colors.border(win.dark) }
                NoteButton { objectName: "bulletButton"; iconName: "format-list-unordered"; label: i18n("List (Ctrl+Shift+L)"); tint: win.ink; checked: editor.list === "bullet"; onClicked: editor.setList("bullet") }
                NoteButton { objectName: "checkButton"; iconName: "checkbox"; label: i18n("Check list (Ctrl+Shift+T)"); tint: win.ink; checked: editor.list === "check"; onClicked: editor.setList("check") }
                NoteButton { objectName: "numberButton"; iconName: "format-list-ordered"; label: i18n("Numbered list (Ctrl+Shift+O)"); tint: win.ink; checked: editor.list === "number"; onClicked: editor.setList("number") }
                Rectangle { Layout.preferredWidth: 1; Layout.preferredHeight: Kirigami.Units.gridUnit; color: Colors.border(win.dark) }
                NoteButton { objectName: "linkButton"; iconName: "insert-link"; label: i18n("Link (Ctrl+K)"); tint: win.ink; checked: editor.link !== ""; onClicked: linkPopup.openFor(editor.link) }
                NoteButton { objectName: "imageButton"; iconName: "insert-image"; label: i18n("Picture"); tint: win.ink; onClicked: imageDialog.open() }
                Item { Layout.fillWidth: true }
            }
        }

        // ---- resizing at the edges ------------------------------------------------------------
        Repeater {
            model: win.collapsed ? [
                { e: Qt.LeftEdge, c: Qt.SizeHorCursor }, { e: Qt.RightEdge, c: Qt.SizeHorCursor }] : [
                { e: Qt.LeftEdge, c: Qt.SizeHorCursor }, { e: Qt.RightEdge, c: Qt.SizeHorCursor },
                { e: Qt.BottomEdge, c: Qt.SizeVerCursor },
                { e: Qt.BottomEdge | Qt.LeftEdge, c: Qt.SizeBDiagCursor }]
            delegate: MouseArea {
                required property var modelData
                readonly property int edge: modelData.e
                readonly property int grip: 5
                readonly property int corner: 14
                x: (edge & Qt.RightEdge) ? paper.width - grip : 0
                y: (edge & Qt.BottomEdge) ? paper.height - ((edge & Qt.LeftEdge) ? corner : grip) : win.barHeight
                width: (edge & Qt.BottomEdge) ? ((edge & Qt.LeftEdge) ? corner : paper.width) : grip
                height: (edge & Qt.BottomEdge) ? ((edge & Qt.LeftEdge) ? corner : grip) : paper.height - win.barHeight
                cursorShape: modelData.c
                hoverEnabled: true
                onPressed: win.startSystemResize(edge)
            }
        }
        // the grip in the corner
        MouseArea {
            id: grip
            objectName: "grip"
            visible: !win.collapsed
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            width: Kirigami.Units.gridUnit
            height: width
            cursorShape: Qt.SizeFDiagCursor
            hoverEnabled: true
            onPressed: win.startSystemResize(Qt.RightEdge | Qt.BottomEdge)
            Canvas {
                anchors.fill: parent
                anchors.margins: 4
                opacity: grip.containsMouse ? 0.7 : 0.35
                onPaint: {
                    const ctx = getContext("2d");
                    ctx.reset();
                    ctx.strokeStyle = win.ink;
                    ctx.lineWidth = 1.2;
                    for (const d of [0, 4, 8]) {
                        ctx.beginPath();
                        ctx.moveTo(width, d);
                        ctx.lineTo(d, height);
                        ctx.stroke();
                    }
                }
                Connections {
                    target: win
                    function onInkChanged() { parent.requestPaint(); }
                }
            }
        }
    }

    // ---- the menu ------------------------------------------------------------------------------
    function colorLabel(c) {
        switch (c) {
        case "yellow": return i18n("Yellow");
        case "orange": return i18n("Orange");
        case "pink": return i18n("Pink");
        case "purple": return i18n("Purple");
        case "blue": return i18n("Blue");
        case "teal": return i18n("Teal");
        case "green": return i18n("Green");
        default: return i18n("Grey");
        }
    }
    function menuEntries() {
        return [
            { iconRow: Colors.names.map(c => ({ id: "color:" + c, icon: Desktop.swatch(Colors.dot(c), c === win.noteColor), text: win.colorLabel(c) })) },
            { separator: true },
            { id: "undo", text: i18n("Undo"), icon: "edit-undo", enabled: edit.canUndo, shortcut: "Ctrl+Z" },
            { id: "redo", text: i18n("Redo"), icon: "edit-redo", enabled: edit.canRedo, shortcut: "Ctrl+Shift+Z" },
            { separator: true },
            { id: "above", text: i18n("Always on top"), checkable: true, checked: win.above },
            { id: "collapse", text: win.collapsed ? i18n("Unroll") : i18n("Roll up to the title"), icon: win.collapsed ? "go-down" : "go-up" },
            { id: "pin", text: win.pinned ? i18n("Unpin in the overview") : i18n("Pin in the overview"), icon: "pin" },
            { separator: true },
            { id: "export", text: i18n("Export…"), icon: "document-export" },
            { id: "archive", text: i18n("Archive"), icon: "archive-insert" },
            { id: "hub", text: i18n("All notes"), icon: "view-pim-notes", shortcut: "Ctrl+Shift+F" },
            { separator: true },
            { id: "delete", text: i18n("Delete note"), icon: "edit-delete" }
        ];
    }
    Native.NativeMenu {
        id: menu
        onTriggered: key => {
            if (key.startsWith("color:")) Notes.setColor(win.noteId, key.slice(6));
            else if (key === "undo") edit.undo();
            else if (key === "redo") edit.redo();
            else if (key === "above") Notes.setAbove(win.noteId, !win.above);
            else if (key === "collapse") win.toggleCollapsed();
            else if (key === "pin") Notes.setPinned(win.noteId, !win.pinned);
            else if (key === "export") win.app.hub.exportNote(win.noteId);
            else if (key === "archive") { editor.save(); Notes.setArchived(win.noteId, true); }
            else if (key === "hub") win.app.hub.bringUp();
            else if (key === "delete") { editor.save(); Notes.remove(win.noteId); }
        }
    }

    LinkPopup {
        id: linkPopup
        parent: paper
        ink: win.ink
        paper: Colors.background(win.noteColor, win.dark)
        onApplied: url => editor.setLink(url)
        onRemoved: editor.removeLink()
        onClosed: edit.forceActiveFocus()
    }

    FileDialog {
        id: imageDialog
        title: i18n("Add a picture")
        nameFilters: [i18n("Pictures (*.png *.jpg *.jpeg *.gif *.webp *.bmp *.svg)")]
        onAccepted: editor.insertFile(selectedFile, -1)
    }

    Component.onCompleted: {
        width = noteWidth > 0 ? noteWidth : Kirigami.Units.gridUnit * 15;
        height = collapsed ? barHeight : (noteHeight > 0 ? noteHeight : Kirigami.Units.gridUnit * 15);
        Desktop.place(win, noteX, noteY, above);
        visible = true;
    }
}
