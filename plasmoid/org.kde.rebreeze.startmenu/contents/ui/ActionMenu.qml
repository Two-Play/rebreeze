/*
    Context menu for apps, files and search results: own entries (pin, unpin,
    move to front) first, then the entries the launcher model offers for the
    item (jump list actions such as "New Window", "Edit Application…",
    "Open Containing Folder", "Forget" …).

    A menu in a window of its own, so it may extend beyond the popup. Not
    the native widget menu: that one marks the entry under the pointer in
    the accent colour, this one in the soft grey of the Plasma theme.
    SPDX-License-Identifier: LGPL-2.1-or-later
*/
import QtQuick
import QtQuick.Controls as QQC2
import org.kde.plasma.components as PlasmaComponents3

Item {
    id: actionMenu

    // called with (actionId, actionArgument) for entries of the model
    property var modelHandler: null

    // for tests
    readonly property alias menu: menu

    function clear() {
        while (menu.count > 0)
            menu.takeItem(0).destroy();
    }

    // at (x, y) of visualParent; a negative y opens upwards, ending there
    function show(visualParent, x, y, ownEntries, modelActions, handler) {
        menu.close();
        clear();
        modelHandler = handler;
        const own = ownEntries || [];
        own.forEach(e => menu.addItem(ownItem.createObject(null, { entry: e })));
        // separators only between entries, never doubled or at the ends
        let count = own.length;
        let pendingSeparator = own.length > 0;
        (modelActions || []).forEach(a => {
            if (!a)
                return;
            if (a.type === "separator") {
                pendingSeparator = count > 0;
                return;
            }
            if (pendingSeparator)
                menu.addItem(separatorItem.createObject(null));
            pendingSeparator = false;
            ++count;
            if (a.type === "title")
                menu.addItem(titleItem.createObject(null, { text: a.text || "" }));
            else
                menu.addItem(modelItem.createObject(null, { action: a }));
        });
        if (count === 0)
            return false;
        menu.parent = visualParent;
        menu.atX = x;
        menu.atY = y;
        menu.currentIndex = -1;
        menu.open();
        return true;
    }

    function close() {
        menu.close();
    }

    PlasmaComponents3.Menu {
        id: menu
        property real atX
        property real atY
        x: atX
        y: atY < 0 ? atY - height : atY
        popupType: QQC2.Popup.Window
        focus: true
    }

    Component {
        id: separatorItem
        PlasmaComponents3.MenuSeparator {}
    }

    Component {
        id: titleItem
        PlasmaComponents3.MenuItem {
            enabled: false
            font.bold: true
        }
    }

    Component {
        id: ownItem
        PlasmaComponents3.MenuItem {
            property var entry
            text: entry.text
            icon.name: typeof entry.icon === "string" ? entry.icon : ""
            onClicked: entry.run()
        }
    }

    Component {
        id: modelItem
        PlasmaComponents3.MenuItem {
            property var entry
            text: entry.text || ""
            icon.name: typeof entry.icon === "string" ? entry.icon : ""
            enabled: entry.disabled !== true
            checkable: entry.checkable === true
            checked: entry.checked === true
            onClicked: {
                if (actionMenu.modelHandler)
                    actionMenu.modelHandler(entry.actionId, entry.actionArgument);
            }
        }
    }
}
