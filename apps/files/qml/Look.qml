/*
    What only the file manager needs on top of the shared Style: the height
    of the raised band, shown names, previews and the menu helpers.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
pragma Singleton
import QtQuick
import org.kde.kirigami as Kirigami
import ReBreeze.Files
import ReBreeze.Ui

QtObject {
    // colours, sizes and glass come from the shared Style (ReBreeze.Ui);
    // only what is the file manager's own lives here
    // the height of the bars in the raised band (tabs, address, commands)
    readonly property int barHeight: Math.round(Kirigami.Units.gridUnit * 1.9)

    // the shown name, without extension when those are switched off
    function displayName(name, isDir) {
        if (Files.showExtensions || isDir) return name;
        const n = Files.baseNameLength(name, false);
        return n > 0 ? name.substring(0, n) : name;
    }
    // image://thumb/… for a file that has a preview
    function thumb(url, modified) {
        const t = modified && modified.getTime ? modified.getTime() : 0;
        return "image://thumb/" + encodeURIComponent(url.toString()) + "@" + t;
    }

    // opens a context menu right at a point of an item (the pointer), to the
    // bottom right like the Explorer; menus are drawn inside the window (as
    // separate Wayland popups they ended up in the wrong place), so where one
    // does not fit below or to the right it opens up or to the left of the
    // pointer instead of being pushed away from it
    function popupAt(menu, item, x, y) {
        const win = item.Window.window;
        const p = item.mapToItem(null, x, y);
        let dx = 0, dy = 0;
        if (win) {
            const w = menu.implicitWidth, h = menu.implicitHeight;
            if (p.y + h > win.height && p.y - h >= 0) dy = -h;
            if (p.x + w > win.width && p.x - w >= 0) dx = -w;
        }
        show(menu, item, x + dx, y + dy);
    }
    // runs fn once no menu is open any more
    function whenMenusClosed(fn) {
        const prev = current;
        if (prev && prev.visible) {
            const go = () => {
                prev.closed.disconnect(go);
                Qt.callLater(fn);
            };
            prev.closed.connect(go);
        } else {
            Qt.callLater(fn);
        }
    }
    // a button's menu: clicking the button again closes it (the click that
    // closes an open menu also reaches the button, it must not reopen it)
    function toggle(menu, item, x, y) {
        if (menu.visible || Date.now() - (closedAt.get(menu) || 0) < 350) {
            menu.close();
            return;
        }
        show(menu, item, x, y);
    }

    // the menu shown last; a new menu waits until it is gone: Wayland
    // attaches a popup created while another is still there (fading out) to
    // that one, and it then appears in the wrong place
    property var current: null
    property var closedAt: new Map()
    property var tracked: new Set()
    function show(menu, item, x, y) {
        const prev = current;
        if (prev && prev.visible) {
            const go = () => {
                prev.closed.disconnect(go);
                Qt.callLater(() => show(menu, item, x, y));
            };
            prev.closed.connect(go);
            prev.close();
            return;
        }
        if (!tracked.has(menu)) {
            tracked.add(menu);
            menu.aboutToHide.connect(() => closedAt.set(menu, Date.now()));
        }
        current = menu;
        menu.popup(item, x, y);
    }
}
