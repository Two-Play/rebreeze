/*
    ReBreeze desktop shortcuts (docs/windows.md): KWin has shortcuts to go
    from one virtual desktop to the next, but none to make or close one.

    - Meta+Ctrl+D   a new desktop right of the current one, and go there
    - Meta+Ctrl+F4  close the current desktop; its windows move to the
                    neighbour (KWin does that), the last desktop stays

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import org.kde.kwin as KWinComponents

Item {
    id: root

    function add() {
        const desktops = KWinComponents.Workspace.desktops;
        const current = KWinComponents.Workspace.currentDesktop;
        let position = desktops.length;
        for (let i = 0; i < desktops.length; ++i) {
            if (desktops[i].id === current.id) {
                position = i + 1;
            }
        }
        // KWin's own limit (the overview's "Add" button stops there too)
        if (desktops.length >= 20) {
            return;
        }
        const before = desktops.length;      // the list itself may be a live one
        KWinComponents.Workspace.createDesktop(position, "");
        const now = KWinComponents.Workspace.desktops;
        if (now.length > before && position < now.length) {
            KWinComponents.Workspace.currentDesktop = now[position];
        }
    }

    function removeCurrent() {
        if (KWinComponents.Workspace.desktops.length > 1) {
            KWinComponents.Workspace.removeDesktop(KWinComponents.Workspace.currentDesktop);
        }
    }

    KWinComponents.ShortcutHandler {
        name: "ReBreeze Add Desktop"
        text: i18nd("rebreeze-windows", "Add a virtual desktop")
        sequence: "Meta+Ctrl+D"
        onActivated: root.add()
    }
    KWinComponents.ShortcutHandler {
        name: "ReBreeze Remove Desktop"
        text: i18nd("rebreeze-windows", "Close the current virtual desktop")
        sequence: "Meta+Ctrl+F4"
        onActivated: root.removeCurrent()
    }
}
