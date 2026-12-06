/*
    The file manager's own surfaces on top of the shared Style: the raised
    band with tabs, navigation and commands (like the Windows 11 Explorer)
    and the colours of selected and hovered files.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
pragma Singleton
import QtQuick
import org.kde.kirigami as Kirigami
import ReBreeze.Files
import ReBreeze.Ui

QtObject {
    // see-through surfaces over the blurred desktop
    readonly property bool glass: Files.transparency
    // what the compositor is asked for
    readonly property bool blur: glass && Files.blur
    function glassy(c, alpha) { return glass ? Qt.rgba(c.r, c.g, c.b, alpha) : c; }
    // the window behind everything: tabs, side bar
    // (clearly more see-through than the band, so the active tab stands out)
    readonly property color window: glassy(Style.window, Style.dark ? 0.5 : 0.58)
    // the band above the files: active tab, address bar, command bar
    // the same, never see-through (dialogs)
    readonly property color raisedSolid: Style.dark ? Qt.tint(Style.window, Qt.rgba(1, 1, 1, 0.045)) : Qt.tint(Style.window, Qt.rgba(1, 1, 1, 0.55))
    readonly property color raised: glassy(Style.dark ? Qt.tint(Style.window, Qt.rgba(1, 1, 1, glass ? 0.07 : 0.045)) : Qt.tint(Style.window, Qt.rgba(1, 1, 1, 0.55)), 0.82)
    // where the files are, nearly solid so they stay easy to read
    readonly property color content: glassy(Style.content, 0.82)
    // fields inside the band (address bar, search)
    readonly property color field: Style.field
    readonly property color fieldBorder: Style.fieldBorder
    readonly property color hover: Style.navHover
    readonly property color selected: Style.selected
    readonly property color selectedHover: Style.selectedHover
    readonly property color selectedBorder: Style.selectedBorder
    readonly property color dropTarget: Style.dropTarget
    readonly property color separator: Style.separator
    readonly property int rowHeight: Style.rowHeight
    readonly property int barHeight: Math.round(Kirigami.Units.gridUnit * 1.9)
    readonly property int fast: Style.fast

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
