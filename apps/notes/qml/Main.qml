/*
    The notes program: a window for each note on the desktop (the open
    ones; NoteWindow) and the overview of all notes (Hub).

    The program ends when the overview is closed and no note is on the
    desktop, unless it runs as the background part (--background), which
    starts with the session and stays.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import ReBreeze.Notes

QtObject {
    id: root

    readonly property NoteFilter desktopNotes: NoteFilter {
        store: Notes
        mode: "desktop"
    }

    // the note to give the keyboard to once its window is there
    property string focusNext: ""

    property Hub hub: Hub {
        app: root
    }

    property Instantiator windows: Instantiator {
        model: root.desktopNotes
        delegate: NoteWindow {
            app: root
        }
        onObjectAdded: (index, win) => {
            if (win.noteId === root.focusNext) {
                root.focusNext = "";
                win.focusText();
            }
        }
        onObjectRemoved: (index, win) => Qt.callLater(root.maybeQuit)
    }

    function windowFor(id) {
        for (let i = 0; i < windows.count; ++i) {
            const w = windows.objectAt(i);
            if (w && w.noteId === id) return w;
        }
        return null;
    }
    function allWindows() {
        const out = [];
        for (let i = 0; i < windows.count; ++i) if (windows.objectAt(i)) out.push(windows.objectAt(i));
        return out;
    }

    // a new note: beside the one it came from, or where KWin puts it
    function newNote(from) {
        let x = -1, y = -1;
        const w = from ? windowFor(from) : null;
        if (w) {
            const n = Notes.get(from);
            if (n.noteX >= 0 || n.noteY >= 0) {
                x = n.noteX + 36;
                y = n.noteY + 36;
            }
        }
        focusNext = "";
        const id = Notes.create(Settings.defaultColor, "", x, y);
        const created = windowFor(id);
        if (created) created.focusText();
        else focusNext = id;
        return id;
    }

    // a note from the overview: on the desktop and in front
    function showNote(id) {
        if (Notes.get(id).archived) Notes.setArchived(id, false);
        if (Notes.get(id).collapsed) Notes.setCollapsed(id, false);
        Notes.setOpen(id, true);
        const w = windowFor(id);
        if (w) w.bringUp();
    }

    function maybeQuit() {
        if (Desktop.background || hub.visible || Notes.openCount > 0) return;
        Qt.quit();
    }

    // a second start of the program
    readonly property Connections requests: Connections {
        target: Desktop
        function onHubRequested() { root.hub.bringUp(); }
        function onNewNoteRequested() { root.newNote(""); }
    }

    Component.onCompleted: {
        if (startNew) newNote("");
        else if (!Desktop.background) hub.bringUp();
        // nothing to show at all: the overview after all
        if (!hub.visible && Notes.openCount === 0 && !Desktop.background) hub.bringUp();
    }
}
