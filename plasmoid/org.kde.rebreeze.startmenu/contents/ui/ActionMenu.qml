/*
    Context menu for apps, files and search results: own entries (pin, unpin,
    move to front) first, then the entries the launcher model offers for the
    item (jump list actions such as "New Window", "Edit Application…",
    "Open Containing Folder", "Forget" …).

    A native menu (PlasmaExtras.Menu), so it gets the translucent ReBreeze
    menu style and may extend beyond the popup.
    SPDX-License-Identifier: LGPL-2.1-or-later
*/
import QtQuick
import org.kde.plasma.extras as PlasmaExtras

Item {
    id: actionMenu

    // called with (actionId, actionArgument) for entries of the model
    property var modelHandler: null

    function show(visualParent, x, y, ownEntries, modelActions, handler) {
        menu.clearMenuItems();
        modelHandler = handler;
        const own = ownEntries || [];
        own.forEach(e => {
            const item = ownItem.createObject(menu, { entry: e });
            menu.addMenuItem(item);
        });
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
                menu.addMenuItem(separatorItem.createObject(menu));
            pendingSeparator = false;
            ++count;
            if (a.type === "title")
                menu.addSection(a.text || "");
            else
                menu.addMenuItem(modelItem.createObject(menu, { action: a }));
        });
        if (count === 0)
            return false;
        menu.visualParent = visualParent;
        menu.open(x, y);
        return true;
    }

    function close() {
        menu.close();
    }

    PlasmaExtras.Menu {
        id: menu
        placement: PlasmaExtras.Menu.FloatingPopup
    }

    Component {
        id: separatorItem
        PlasmaExtras.MenuItem {
            separator: true
        }
    }

    Component {
        id: ownItem
        PlasmaExtras.MenuItem {
            property var entry
            text: entry.text
            icon: entry.icon
            onClicked: entry.run()
        }
    }

    Component {
        id: modelItem
        PlasmaExtras.MenuItem {
            property var action
            text: action.text || ""
            icon: action.icon || null
            enabled: action.disabled !== true
            checkable: action.checkable === true
            checked: action.checked === true
            onClicked: {
                if (actionMenu.modelHandler)
                    actionMenu.modelHandler(action.actionId, action.actionArgument);
            }
        }
    }
}
