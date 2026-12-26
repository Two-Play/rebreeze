/*
    The files of a folder in one of three views – details (columns), tiles
    and icons – with the usual selection rules: click, Ctrl+click,
    Shift+click, a selection rectangle on the free space, arrow keys and
    typing the first letters of a name. Dragging takes the selection along
    (also to other apps), files dropped on a folder go into it. F2 or a
    second slow click renames in place. Space shows the selection in the
    quick preview (apps/quicklook).

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import ReBreeze.Files
import ReBreeze.Ui

// a plain Item, not a FocusScope: giving it the focus must not hand the
// keyboard back to a rename field that was used last
Item {
    id: fv

    required property Item tab
    required property var model

    property int currentIndex: -1
    property int anchorIndex: -1
    property string renamingUrl: ""
    property int dropRow: -1
    property string typed: ""

    readonly property string mode: Files.viewMode
    readonly property bool details: mode === "details"
    readonly property var flick: viewLoader.item
    readonly property int columns: details || !flick ? 1 : Math.max(1, Math.floor(flick.width / flick.cellWidth))

    // details columns (the name takes the rest)
    property real colModified: Kirigami.Units.gridUnit * 9
    property real colType: Kirigami.Units.gridUnit * 9
    property real colSize: Kirigami.Units.gridUnit * 5.5
    property real colFolder: Kirigami.Units.gridUnit * 12
    // the widths are kept (in grid units, so they follow the font): when a
    // column was resized the mouse is released, and the next view starts with them
    function saveColumns() {
        const gu = Kirigami.Units.gridUnit;
        Files.columnWidths = [colModified, colType, colSize, colFolder].map(w => (w / gu).toFixed(1)).join(",");
    }
    function loadColumns() {
        const p = Files.columnWidths.split(",").map(Number);
        if (p.length !== 4 || p.some(w => !(w >= 4 && w <= 60))) return;
        const gu = Kirigami.Units.gridUnit;
        colModified = p[0] * gu;
        colType = p[1] * gu;
        colSize = p[2] * gu;
        colFolder = p[3] * gu;
    }
    Component.onCompleted: loadColumns()
    readonly property real sidePad: Kirigami.Units.smallSpacing * 2
    // when the view gets narrow the other columns give way to the name
    // in a really narrow view (split) the type makes way
    readonly property bool showType: room >= Kirigami.Units.gridUnit * 28
    readonly property real fixedWidth: colModified + (showType ? colType : 0) + colSize + (model.isSearch ? colFolder : 0)
    readonly property real room: width - sidePad * 2 - Kirigami.Units.gridUnit
    readonly property real shrink: Math.max(0.45, Math.min(1, (room - Kirigami.Units.gridUnit * 10) / fixedWidth))
    readonly property real wModified: colModified * shrink
    readonly property real wType: showType ? colType * shrink : 0
    readonly property real wSize: colSize * shrink
    readonly property real wFolder: colFolder * shrink
    readonly property real colName: Math.max(Kirigami.Units.gridUnit * 6, room - fixedWidth * shrink)

    focus: true
    activeFocusOnTab: true

    // ---- actions ------------------------------------------------------------------

    function activate(row) {
        if (!model.isSelected(row)) {
            model.select(row);
            anchorIndex = row;
        }
        activateSelection();
    }
    function activateSelection() {
        renameTimer.stop();
        const rows = model.selectedRows();
        if (!rows.length) return;
        const urls = [], dirs = [], mimes = [];
        for (const r of rows) {
            const it = model.get(r);
            urls.push(it.targetUrl);
            dirs.push(it.isDir);
            mimes.push(it.mimeType);
        }
        tab.activate(urls, dirs, mimes);
    }
    function startRename() {
        if (model.isTrash || model.isSearch) return;
        // several at once: numbered or with text replaced, after a preview
        if (model.selectionCount > 1 && !tab.picker) {
            if (model.writable) tab.batchRename();
            return;
        }
        let row = currentIndex;
        if (!model.isSelected(row)) {
            const rows = model.selectedRows();
            if (!rows.length) return;
            row = rows[0];
        }
        currentIndex = row;
        flick.positionViewAtIndex(row, ItemView.Contain);
        renamingUrl = model.get(row).url.toString();
    }
    function finishRename(url, text, commit) {
        if (renamingUrl !== url.toString()) return;
        renamingUrl = "";
        fv.forceActiveFocus();
        if (!commit) {
            tab.hideMessage();
            return;
        }
        const error = Files.rename(url, text);
        if (error !== "") tab.showMessage(error);
        else tab.hideMessage();
    }
    // Enter on a name that cannot be used: say why, keep editing
    function refuseName(url, text) {
        const error = Files.renameError(url, text);
        if (error !== "") tab.showMessage(error);
        return error !== "";
    }
    function moveTo(next, modifiers) {
        if (next < 0 || next >= model.count) return;
        if (modifiers & Qt.ShiftModifier) {
            if (anchorIndex < 0) anchorIndex = currentIndex < 0 ? 0 : currentIndex;
            model.selectRange(anchorIndex, next, modifiers & Qt.ControlModifier);
        } else if (!(modifiers & Qt.ControlModifier)) {
            model.select(next);
            anchorIndex = next;
        }
        currentIndex = next;
        flick.positionViewAtIndex(next, ItemView.Contain);
    }
    function rowAt(x, y) {
        if (!flick) return -1;
        const p = fv.mapToItem(flick.contentItem, x, y);
        return flick.indexAt(p.x, p.y);
    }
    // the Menu key: below the current item
    function menuPointFor(row) {
        const item = flick && row >= 0 ? flick.itemAtIndex(row) : null;
        if (!item) return Qt.point(width / 2, height / 3);
        return item.mapToItem(fv, Kirigami.Units.gridUnit * 2, item.height);
    }
    function urlsOfSelection() { return model.selectedUrls(); }

    // ---- presses on items (shared by the three views) -----------------------------

    property int pressRow: -1
    property point pressPos
    property bool dragging: false
    property int pendingRow: -1      // decided on release (Ctrl toggles, a click on a selected item narrows)
    property bool pendingToggle: false
    property bool wasOnlySelected: false
    property bool doubleClicked: false  // the release of a double click must not start renaming
    property double lastPress: 0
    // click timing: two presses closer than the double-click time are a
    // double click (open); a second press on the only selected item that
    // comes later than slowClickGap is a slow click and renames after
    // renameDelay (a third press within the double-click time opens
    // instead). Both stay below a second, also with a long system setting.
    readonly property int doubleClickTime: Qt.styleHints.mouseDoubleClickInterval
    readonly property int slowClickGap: Math.min(doubleClickTime + 100, 900)
    readonly property int renameDelay: Math.min(doubleClickTime + 50, 900)

    function itemPressed(row, mouse, item) {
        fv.forceActiveFocus();
        // a second press soon after the first one is a double click, not a slow click
        const now = Date.now();
        const gap = now - lastPress;
        const quick = gap < doubleClickTime && pressRow === row;
        lastPress = now;
        // any press cancels a rename that is about to start
        renameTimer.stop();
        pressRow = row;
        pressPos = item.mapToItem(fv, mouse.x, mouse.y);
        dragging = false;
        pendingRow = -1;
        // a slow second click renames; two taps just a little slower than
        // a double click (touchpads) must not, so it has to be a bit slower
        wasOnlySelected = !quick && gap >= slowClickGap && model.isSelected(row) && model.selectionCount === 1;
        if (mouse.button === Qt.RightButton) {
            if (!model.isSelected(row)) {
                model.select(row);
                anchorIndex = row;
            }
            currentIndex = row;
            return;
        }
        if (mouse.modifiers & Qt.ShiftModifier) {
            if (anchorIndex < 0) anchorIndex = row;
            model.selectRange(anchorIndex, row, mouse.modifiers & Qt.ControlModifier);
        } else if (mouse.modifiers & Qt.ControlModifier) {
            pendingRow = row;
            pendingToggle = true;
        } else if (!model.isSelected(row)) {
            model.select(row);
            anchorIndex = row;
        } else {
            pendingRow = row;
            pendingToggle = false;
        }
        currentIndex = row;
    }
    function itemMoved(row, mouse, item) {
        if (pressRow !== row || dragging || !(mouse.buttons & Qt.LeftButton)) return;
        // no dragging files around while a name is being edited
        if (renamingUrl !== "") return;
        const p = item.mapToItem(fv, mouse.x, mouse.y);
        if (Math.abs(p.x - pressPos.x) + Math.abs(p.y - pressPos.y) < Qt.styleHints.startDragDistance) return;
        dragging = true;
        if (!model.isSelected(row)) model.toggle(row);
        pendingRow = -1;
        const it = model.get(row);
        const urls = model.selectedUrls();
        // the drag runs its own event loop; hovering a folder while it runs
        // can open it and destroy this delegate, so it may not run inside
        // the delegate's handler
        Qt.callLater(() => {
            Files.startDrag(fv, urls, it.iconName);
            fv.dragging = false;
        });
    }
    function itemReleased(row, mouse) {
        if (mouse.button === Qt.RightButton) {
            contextMenu.openFor(row, pressPos);
            return;
        }
        if (doubleClicked) {
            doubleClicked = false;
            pendingRow = -1;
            return;
        }
        if (dragging || pendingRow !== row) return;
        if (pendingToggle) {
            model.toggle(row);
            anchorIndex = row;
        } else {
            model.select(row);
            anchorIndex = row;
        }
        pendingRow = -1;
        // a slow second click on the only selected item renames it (after
        // the double-click time, so a double click never gets here)
        if (!pendingToggle && wasOnlySelected && !Files.singleClick && !(mouse.modifiers & (Qt.ShiftModifier | Qt.ControlModifier))) {
            renameTimer.row = row;
            renameTimer.restart();
        }
    }
    function itemClicked(row, mouse) {
        if (Files.singleClick && mouse.button === Qt.LeftButton && !(mouse.modifiers & (Qt.ShiftModifier | Qt.ControlModifier)) && !dragging) later(row);
    }
    function itemDoubleClicked(row, mouse) {
        renameTimer.stop();
        doubleClicked = true;
        if (mouse.button === Qt.LeftButton && !Files.singleClick) later(row);
    }
    // opening a folder resets the model and destroys the delegate whose
    // mouse handler is running, so the activation waits for the next turn
    function later(row) {
        Qt.callLater(() => activate(row));
    }
    Timer {
        id: renameTimer
        property int row: -1
        interval: fv.renameDelay
        onTriggered: {
            // not when the window lost the focus meanwhile (an app was opened)
            if (fv.activeFocus && fv.Window.active && !fv.dragging && fv.model.isSelected(row) && fv.model.selectionCount === 1) fv.startRename();
        }
    }

    // ---- keyboard -------------------------------------------------------------------

    Timer {
        id: typedReset
        interval: 1000
        onTriggered: fv.typed = ""
    }
    Keys.onPressed: e => {
        const n = model.count;
        const cur = currentIndex;
        const ctrl = e.modifiers & Qt.ControlModifier;
        const shift = e.modifiers & Qt.ShiftModifier;
        const rows = flick ? Math.max(1, Math.floor(flick.height / (details ? Style.rowHeight : flick.cellHeight))) : 1;
        let next = -2;
        switch (e.key) {
        case Qt.Key_Up: next = cur < 0 ? 0 : cur - columns; break;
        case Qt.Key_Down: next = cur < 0 ? 0 : Math.min(n - 1, cur + columns); break;
        case Qt.Key_Left: if (!details) next = cur < 0 ? 0 : cur - 1; break;
        case Qt.Key_Right: if (!details) next = cur < 0 ? 0 : Math.min(n - 1, cur + 1); break;
        case Qt.Key_Home: next = 0; break;
        case Qt.Key_End: next = n - 1; break;
        case Qt.Key_PageUp: next = Math.max(0, cur - rows * columns); break;
        case Qt.Key_PageDown: next = Math.min(n - 1, cur + rows * columns); break;
        case Qt.Key_Return:
        case Qt.Key_Enter:
            if (e.modifiers & Qt.AltModifier) Files.properties(model.selectedUrls());
            else activateSelection();
            e.accepted = true;
            return;
        case Qt.Key_Delete:
            if (model.selectionCount) {
                if (shift || model.isTrash) Files.remove(model.selectedUrls());
                else Files.trash(model.selectedUrls());
            }
            e.accepted = true;
            return;
        case Qt.Key_F2:
            startRename();
            e.accepted = true;
            return;
        case Qt.Key_Backspace:
            tab.back();
            e.accepted = true;
            return;
        case Qt.Key_Menu:
            contextMenu.openFor(model.selectionCount ? (model.isSelected(cur) ? cur : model.selectedRows()[0]) : -1, menuPointFor(cur));
            e.accepted = true;
            return;
        case Qt.Key_Escape:
            if (model.loading) model.stop();
            typed = "";
            model.clearSelection();
            e.accepted = true;
            return;
        case Qt.Key_Space:
            if (ctrl && cur >= 0) {
                model.toggle(cur);
                anchorIndex = cur;
                e.accepted = true;
                return;
            }
            if (typed === "") {
                // the quick preview of the selection; again: closes it
                if (!e.isAutoRepeat) togglePreview();
                e.accepted = true;
                return;
            }
            break;
        }
        if (ctrl && !(e.modifiers & Qt.AltModifier)) {
            switch (e.key) {
            case Qt.Key_A: model.selectAll(); e.accepted = true; return;
            case Qt.Key_C:
                if (shift) Files.copyPath(model.selectedUrls());
                else Files.copy(model.selectedUrls());
                e.accepted = true;
                return;
            case Qt.Key_X: if (!model.isTrash) Files.cut(model.selectedUrls()); e.accepted = true; return;
            case Qt.Key_V: if (model.writable) Files.paste(model.url); e.accepted = true; return;
            }
        }
        if (next !== -2) {
            if (n > 0) moveTo(Math.max(0, next), e.modifiers);
            e.accepted = true;
            return;
        }
        // type-ahead: jump to the first name that starts with what was typed
        if (e.text.length === 1 && e.text >= " " && !ctrl && !(e.modifiers & Qt.AltModifier)) {
            typed += e.text;
            typedReset.restart();
            const found = model.find(typed, Math.max(-1, typed.length === 1 ? cur : cur - 1));
            if (found >= 0) moveTo(found, 0);
            e.accepted = true;
        }
    }

    // ---- quick preview (Space) ------------------------------------------------------
    // what its arrow keys go through: the selection when several files are
    // selected, else the whole folder, from the selected (or current) file
    function previewList() {
        const rows = model.selectedRows();
        if (rows.length > 1) {
            return { urls: rows.map(r => model.get(r).targetUrl), index: Math.max(0, rows.indexOf(currentIndex)) };
        }
        const row = rows.length === 1 ? rows[0] : currentIndex;
        if (row < 0 || row >= model.count) return null;
        const urls = [];
        for (let i = 0; i < model.count; ++i) urls.push(model.get(i).targetUrl);
        return { urls: urls, index: row };
    }
    function togglePreview() {
        if (QuickPreview.open) {
            QuickPreview.toggle([], 0, null);
            return;
        }
        const p = previewList();
        if (!p || !QuickPreview.available) return;
        QuickPreview.owner = fv;
        QuickPreview.toggle(p.urls, p.index, fv.Window.window);
    }
    function updatePreview() {
        if (!QuickPreview.open || QuickPreview.owner !== fv || model.selectionCount === 0) return;
        const p = previewList();
        if (p) QuickPreview.update(p.urls, p.index);
    }
    // the selection moved: the open preview follows
    Connections {
        target: fv.model
        function onSelectionChanged() {
            if (QuickPreview.open && QuickPreview.owner === fv) Qt.callLater(fv.updatePreview);
        }
    }
    // the preview's arrow keys: the file is selected here too (within a
    // selection of several, only the current one moves)
    Connections {
        target: QuickPreview
        function onFileChanged(url) {
            if (QuickPreview.owner !== fv) return;
            let row = fv.model.indexOfUrl(url);
            for (let i = 0; row < 0 && i < fv.model.count; ++i) {
                if (fv.model.get(i).targetUrl.toString() === url.toString()) row = i;
            }
            if (row < 0) return;
            fv.currentIndex = row;
            if (!(fv.model.selectionCount > 1 && fv.model.isSelected(row))) {
                fv.model.select(row);
                fv.anchorIndex = row;
            }
            if (fv.flick) fv.flick.positionViewAtIndex(row, ItemView.Contain);
        }
    }

    // ---- selection rectangle on the free space --------------------------------------

    MouseArea {
        id: band
        anchors.fill: parent
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        property point start   // in content coordinates
        property point now
        property bool active: false
        property bool add: false
        property var before: []

        function toContent(x, y) { return fv.mapToItem(fv.flick.contentItem, x, y); }
        function update() {
            const x1 = Math.min(start.x, now.x), x2 = Math.max(start.x, now.x);
            const y1 = Math.min(start.y, now.y), y2 = Math.max(start.y, now.y);
            const rows = [];
            const n = fv.model.count;
            if (fv.details) {
                const h = Style.rowHeight;
                if (x1 < fv.sidePad + fv.colName + Kirigami.Units.gridUnit) {
                    if (fv.model.groupKey === "") {
                        for (let r = Math.max(0, Math.floor(y1 / h)); r <= Math.min(n - 1, Math.floor(y2 / h)); ++r) rows.push(r);
                    } else {
                        // group headings in between: ask the list where rows are
                        const x = fv.sidePad + Kirigami.Units.gridUnit;
                        let r1 = -1, r2 = -1;
                        for (let y = Math.max(0, y1); y <= y2 + h && r1 < 0; y += h / 2) r1 = fv.flick.indexAt(x, y);
                        for (let y = y2; y >= y1 - h && r2 < 0; y -= h / 2) r2 = fv.flick.indexAt(x, y);
                        if (r1 >= 0 && r2 >= r1) for (let r = r1; r <= r2; ++r) rows.push(r);
                    }
                }
            } else {
                const cw = fv.flick.cellWidth, ch = fv.flick.cellHeight, cols = fv.columns;
                const c1 = Math.max(0, Math.floor(x1 / cw)), c2 = Math.min(cols - 1, Math.floor(x2 / cw));
                for (let r = Math.max(0, Math.floor(y1 / ch)); r <= Math.floor(y2 / ch); ++r) {
                    for (let c = c1; c <= c2; ++c) {
                        const i = r * cols + c;
                        if (i < n) rows.push(i);
                    }
                }
            }
            fv.model.setSelected(add ? before.concat(rows.filter(r => before.indexOf(r) < 0)) : rows, false);
        }

        onPressed: mouse => {
            fv.forceActiveFocus();
            fv.renamingUrl = "";
            start = toContent(mouse.x, mouse.y);
            now = start;
            add = mouse.modifiers & (Qt.ControlModifier | Qt.ShiftModifier);
            before = add ? fv.model.selectedRows() : [];
            if (mouse.button === Qt.RightButton) {
                fv.model.clearSelection();
                return;
            }
            if (!add) fv.model.clearSelection();
            active = true;
        }
        onPositionChanged: mouse => {
            if (!active) return;
            now = toContent(mouse.x, mouse.y);
            update();
            // near the edge: scroll along
            scroller.speed = mouse.y < Kirigami.Units.gridUnit ? -1 : mouse.y > height - Kirigami.Units.gridUnit ? 1 : 0;
            scroller.lastX = mouse.x;
            scroller.lastY = mouse.y;
        }
        onReleased: mouse => {
            if (mouse.button === Qt.RightButton) {
                fv.contextMenu.openFor(-1, Qt.point(mouse.x, mouse.y));
                return;
            }
            active = false;
            scroller.speed = 0;
        }
        onCanceled: {
            active = false;
            scroller.speed = 0;
        }

        Timer {
            id: scroller
            property int speed: 0
            property real lastX
            property real lastY
            running: speed !== 0 && band.active
            interval: 16
            repeat: true
            onTriggered: {
                const f = fv.flick;
                const maxY = Math.max(f.originY, f.contentHeight + f.originY - f.height + f.bottomMargin);
                f.contentY = Math.max(f.originY - f.topMargin, Math.min(maxY, f.contentY + speed * Kirigami.Units.gridUnit * 0.6));
                band.now = band.toContent(lastX, lastY);
                band.update();
            }
        }
    }

    // the column headings, above the list (not over it: with a see-through
    // window the rows would show through while scrolling under them)
    Rectangle {
        id: columnHeader
        visible: fv.details
        width: fv.width
        height: visible ? Style.rowHeight + Kirigami.Units.smallSpacing : 0
        z: 2
        color: "transparent"
        Row {
            x: fv.sidePad
            height: parent.height
            Column { width: Kirigami.Units.smallSpacing * 2; height: 1 }
            HeaderCell { width: fv.colName - Kirigami.Units.smallSpacing * 2; key: "name"; text: i18n("Name") }
            HeaderCell {
                visible: fv.model.isSearch
                width: fv.wFolder
                text: i18n("Folder")
                onResized: w => fv.colFolder = w / fv.shrink
                onResizeFinished: fv.saveColumns()
            }
            HeaderCell { width: fv.wModified; key: "modified"; text: i18n("Date modified"); onResized: w => fv.colModified = w / fv.shrink; onResizeFinished: fv.saveColumns() }
            HeaderCell { visible: fv.showType; width: fv.wType; key: "type"; text: i18n("Type"); onResized: w => fv.colType = w / fv.shrink; onResizeFinished: fv.saveColumns() }
            HeaderCell { width: fv.wSize; key: "size"; text: i18n("Size"); alignRight: true; onResized: w => fv.colSize = w / fv.shrink; onResizeFinished: fv.saveColumns() }
        }
        Rectangle {
            anchors.bottom: parent.bottom
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.leftMargin: fv.sidePad
            anchors.rightMargin: fv.sidePad
            height: 1
            color: Style.separator
        }
    }

    Loader {
        id: viewLoader
        anchors.fill: parent
        anchors.topMargin: columnHeader.height
        sourceComponent: fv.details ? detailsView : gridView
    }

    // the rectangle itself, drawn over the files
    Rectangle {
        visible: band.active && (Math.abs(band.now.x - band.start.x) > 2 || Math.abs(band.now.y - band.start.y) > 2)
        // content coordinates back to the view (they move while scrolling)
        readonly property real cx: fv.flick ? fv.flick.contentX : 0
        readonly property real cy: fv.flick ? fv.flick.contentY : 0
        // (the list may sit below the column headings)
        readonly property point a: Qt.point(band.start.x - cx + viewLoader.x, band.start.y - cy + viewLoader.y)
        readonly property point b: Qt.point(band.now.x - cx + viewLoader.x, band.now.y - cy + viewLoader.y)
        x: Math.min(a.x, b.x)
        y: Math.min(a.y, b.y)
        width: Math.abs(a.x - b.x)
        height: Math.abs(a.y - b.y)
        color: Style.alpha(Style.accent, 0.18)
        border.color: Style.alpha(Style.accent, 0.8)
        radius: 2
    }

    // ---- drop -----------------------------------------------------------------------

    function dropTarget() {
        return dropRow >= 0 ? model.get(dropRow).targetUrl : (model.writable ? model.url : "");
    }

    DropArea {
        anchors.fill: parent
        onPositionChanged: d => {
            const r = fv.rowAt(d.x, d.y);
            fv.dropRow = r >= 0 && fv.model.get(r).isDir && !(fv.dragging && fv.model.isSelected(r)) ? r : -1;
            dropScroll.speed = d.y < Kirigami.Units.gridUnit * 1.5 ? -1 : d.y > height - Kirigami.Units.gridUnit * 1.5 ? 1 : 0;
            if (d.hasUrls) Files.dragOver(d.urls, fv.dropTarget());
        }
        onExited: {
            Files.dragEnd();
            fv.dropRow = -1;
            dropScroll.speed = 0;
        }
        onDropped: d => {
            dropScroll.speed = 0;
            const target = fv.dropTarget();
            Files.dragEnd();
            fv.dropRow = -1;
            if (!d.hasUrls || target.toString() === "") return;
            Files.drop(d.urls, target, "");
            d.accept(Qt.CopyAction);
        }
        Timer {
            id: dropScroll
            property int speed: 0
            running: speed !== 0
            interval: 16
            repeat: true
            onTriggered: {
                const f = fv.flick;
                const maxY = Math.max(f.originY, f.contentHeight + f.originY - f.height);
                f.contentY = Math.max(f.originY - f.topMargin, Math.min(maxY, f.contentY + speed * Kirigami.Units.gridUnit * 0.5));
            }
        }
    }

    // ---- what arrives here gets selected ----------------------------------------------

    property var arriving: []
    Connections {
        target: Files
        function onArrived(folder, urls) {
            if (folder.toString().replace(/\/$/, "") !== fv.model.url.toString().replace(/\/$/, "")) return;
            fv.arriving = urls;
            arriveTimer.tries = 0;
            arriveTimer.restart();
        }
    }
    Timer {
        id: arriveTimer
        property int tries: 0
        interval: 150
        repeat: true
        onTriggered: {
            const rows = [];
            for (const u of fv.arriving) {
                const r = fv.model.indexOfUrl(u);
                if (r >= 0) rows.push(r);
            }
            if (rows.length === fv.arriving.length || ++tries > 12) {
                stop();
                if (rows.length) {
                    fv.model.setSelected(rows, false);
                    fv.currentIndex = rows[0];
                    fv.anchorIndex = rows[0];
                    fv.flick.positionViewAtIndex(rows[0], ItemView.Contain);
                }
            }
        }
    }
    // a new folder or document: selected and renamed at once
    Connections {
        target: fv.model
        function onNewItemShown(row, rename) {
            fv.currentIndex = row;
            fv.anchorIndex = row;
            fv.flick.positionViewAtIndex(row, ItemView.Contain);
            if (rename) fv.renamingUrl = fv.model.get(row).url.toString();
        }
        function onUrlChanged() {
            fv.currentIndex = -1;
            fv.anchorIndex = -1;
            fv.renamingUrl = "";
            if (fv.flick) fv.flick.positionViewAtBeginning();
        }
    }

    readonly property alias contextMenu: contextMenu
    FileContextMenu {
        id: contextMenu
        view: fv
        tab: fv.tab
    }

    // ---- empty, loading, error ----------------------------------------------------------

    ColumnLayout {
        anchors.horizontalCenter: parent.horizontalCenter
        y: Kirigami.Units.gridUnit * 4
        width: Math.min(parent.width - Kirigami.Units.gridUnit * 2, Kirigami.Units.gridUnit * 24)
        visible: fv.model.count === 0 && (!fv.model.loading || fv.model.error !== "")
        spacing: Kirigami.Units.largeSpacing
        Kirigami.Icon {
            source: fv.model.error ? "dialog-error-symbolic" : fv.model.filter ? "search" : "folder-open"
            isMask: true
            color: Style.subText
            opacity: 0.6
            Layout.alignment: Qt.AlignHCenter
            Layout.preferredWidth: Kirigami.Units.iconSizes.large
            Layout.preferredHeight: Kirigami.Units.iconSizes.large
        }
        QQC2.Label {
            Layout.fillWidth: true
            horizontalAlignment: Text.AlignHCenter
            wrapMode: Text.Wrap
            color: Style.subText
            text: fv.model.error ? fv.model.error
                : fv.model.filter ? i18n("No items match your search.")
                : fv.model.isSearch ? i18n("No results.")
                : i18n("This folder is empty.")
        }
        QQC2.Button {
            visible: fv.model.error !== ""
            Layout.alignment: Qt.AlignHCenter
            text: i18n("Try again")
            icon.name: "view-refresh"
            onClicked: fv.model.reload()
        }
    }
    QQC2.BusyIndicator {
        anchors.centerIn: parent
        running: visible
        visible: fv.model.loading && fv.model.count === 0 && fv.model.error === ""
    }

    // ======================================================================================
    //  details
    // ======================================================================================

    Component {
        id: detailsView
        ListView {
            id: list
            Accessible.role: Accessible.List
            Accessible.name: i18n("Files")
            clip: true
            interactive: false
            model: fv.model
            currentIndex: fv.currentIndex
            highlightFollowsCurrentItem: false
            boundsBehavior: Flickable.StopAtBounds
            bottomMargin: Kirigami.Units.gridUnit
            reuseItems: true
            cacheBuffer: Style.rowHeight * 20
            // "Group by": a heading over every group
            section.property: fv.model.groupKey !== "" ? "group" : ""
            section.criteria: ViewSection.FullString
            section.delegate: Item {
                required property string section
                width: ListView.view ? ListView.view.width : 0
                height: Math.round(Style.rowHeight * 1.5)
                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: fv.sidePad + Kirigami.Units.smallSpacing
                    anchors.rightMargin: fv.sidePad
                    spacing: Kirigami.Units.largeSpacing
                    QQC2.Label {
                        text: parent.parent.section
                        color: Style.accent
                        font.weight: Font.DemiBold
                        Layout.alignment: Qt.AlignBottom
                        Layout.bottomMargin: 3
                    }
                    Rectangle {
                        Layout.fillWidth: true
                        Layout.alignment: Qt.AlignBottom
                        Layout.bottomMargin: 3 + Math.round(Kirigami.Units.gridUnit * 0.4)
                        implicitHeight: 1
                        color: Style.separator
                    }
                }
            }
            Kirigami.WheelHandler {
                target: list
                filterMouseEvents: false
                keyNavigationEnabled: false
            }
            QQC2.ScrollBar.vertical: QQC2.ScrollBar {}

            delegate: Item {
                id: row
                required property int index
                required property var model
                readonly property bool selected: model.selected
                readonly property bool isDrop: fv.dropRow === index
                readonly property bool cut: Files.cutUrls.indexOf(model.url.toString()) >= 0
                Accessible.role: Accessible.ListItem
                Accessible.name: model.name
                Accessible.selected: selected
                width: list.width
                height: Style.rowHeight

                Rectangle {
                    anchors.fill: parent
                    anchors.leftMargin: fv.sidePad
                    anchors.rightMargin: fv.sidePad
                    anchors.topMargin: 1
                    anchors.bottomMargin: 1
                    radius: Style.radius - 1
                    color: row.isDrop ? Style.dropTarget
                        : row.selected ? (mouse.containsMouse ? Style.selectedHover : Style.selected)
                        : mouse.containsMouse ? Style.navHover : "transparent"
                    border.width: fv.activeFocus && fv.currentIndex === row.index ? 1 : 0
                    border.color: Style.selectedBorder
                }

                MouseArea {
                    id: mouse
                    anchors.fill: parent
                    anchors.leftMargin: fv.sidePad
                    anchors.rightMargin: fv.sidePad
                    hoverEnabled: true
                    acceptedButtons: Qt.LeftButton | Qt.RightButton
                    cursorShape: Files.singleClick ? Qt.PointingHandCursor : Qt.ArrowCursor
                    onPressed: m => fv.itemPressed(row.index, m, mouse)
                    onPositionChanged: m => fv.itemMoved(row.index, m, mouse)
                    onReleased: m => fv.itemReleased(row.index, m)
                    onClicked: m => fv.itemClicked(row.index, m)
                    onDoubleClicked: m => fv.itemDoubleClicked(row.index, m)
                }

                Row {
                    x: fv.sidePad + Kirigami.Units.smallSpacing * 2
                    height: parent.height
                    spacing: 0

                    RowLayout {
                        width: fv.colName - Kirigami.Units.smallSpacing * 2
                        height: parent.height
                        spacing: Kirigami.Units.smallSpacing * 2
                        QQC2.CheckBox {
                            visible: Files.checkboxes
                            checked: row.selected
                            padding: 0
                            onClicked: {
                                fv.model.toggle(row.index);
                                fv.anchorIndex = row.index;
                            }
                            Accessible.name: i18n("Select %1", row.model.name)
                        }
                        FileIcon {
                            size: Kirigami.Units.iconSizes.small
                            iconName: row.model.iconName
                            isLink: row.model.isLink
                            faded: row.model.hidden || row.cut
                            Layout.preferredWidth: size
                            Layout.preferredHeight: size
                        }
                        QQC2.Label {
                            visible: fv.renamingUrl !== row.model.url.toString()
                            text: Look.displayName(row.model.name, row.model.isDir)
                            textFormat: Text.PlainText
                            elide: Text.ElideRight
                            opacity: row.model.hidden || row.cut ? 0.6 : 1
                            Layout.fillWidth: true
                        }
                        RenameField {
                            visible: fv.renamingUrl === row.model.url.toString()
                            active: visible
                            fileName: row.model.name
                            isDir: row.model.isDir
                            fileUrl: row.model.url.toString()
                            onDone: (u, t, c) => fv.finishRename(u, t, c)
                            Layout.fillWidth: true
                        }
                    }
                    Cell { visible: fv.model.isSearch; width: fv.wFolder; text: row.model.folder }
                    Cell { width: fv.wModified; text: row.model.modifiedText }
                    Cell { visible: fv.showType; width: fv.wType; text: row.model.typeText }
                    Cell { width: fv.wSize; text: row.model.sizeText; alignRight: true }
                }
            }
        }
    }

    // ======================================================================================
    //  icons and tiles
    // ======================================================================================

    Component {
        id: gridView
        GridView {
            id: grid
            Accessible.role: Accessible.List
            Accessible.name: i18n("Files")
            clip: true
            interactive: false
            model: fv.model
            currentIndex: fv.currentIndex
            highlightFollowsCurrentItem: false
            boundsBehavior: Flickable.StopAtBounds
            topMargin: Kirigami.Units.smallSpacing * 2
            bottomMargin: Kirigami.Units.gridUnit
            leftMargin: fv.sidePad
            rightMargin: fv.sidePad
            reuseItems: true
            cacheBuffer: cellHeight * 4
            readonly property bool tiles: fv.mode === "tiles"
            readonly property real avail: width - leftMargin - rightMargin - 1
            readonly property real minCell: tiles ? Kirigami.Units.gridUnit * 17 : Files.iconSize + Kirigami.Units.gridUnit * 2.2
            cellWidth: Math.floor(avail / Math.max(1, Math.floor(avail / minCell)))
            cellHeight: tiles ? Math.round(Kirigami.Units.gridUnit * 3.8)
                : Files.iconSize + Kirigami.Units.gridUnit * (fv.model.isSearch ? 4.6 : 3.4)
            Kirigami.WheelHandler {
                target: grid
                filterMouseEvents: false
                keyNavigationEnabled: false
            }
            QQC2.ScrollBar.vertical: QQC2.ScrollBar {}

            delegate: Item {
                id: cell
                required property int index
                required property var model
                readonly property bool selected: model.selected
                readonly property bool isDrop: fv.dropRow === index
                readonly property bool cut: Files.cutUrls.indexOf(model.url.toString()) >= 0
                Accessible.role: Accessible.ListItem
                Accessible.name: model.name
                Accessible.selected: selected
                readonly property bool renaming: fv.renamingUrl === model.url.toString()
                // a wrapping rename field may grow over the next row
                z: renaming ? 10 : 0
                width: grid.cellWidth
                height: grid.cellHeight

                Rectangle {
                    id: frame
                    anchors.fill: parent
                    anchors.margins: 2
                    radius: Style.radius
                    color: cell.isDrop ? Style.dropTarget
                        : cell.selected ? (cellMouse.containsMouse ? Style.selectedHover : Style.selected)
                        : cellMouse.containsMouse ? Style.navHover : "transparent"
                    border.width: fv.activeFocus && fv.currentIndex === cell.index ? 1 : 0
                    border.color: Style.selectedBorder
                }

                MouseArea {
                    id: cellMouse
                    anchors.fill: frame
                    hoverEnabled: true
                    acceptedButtons: Qt.LeftButton | Qt.RightButton
                    cursorShape: Files.singleClick ? Qt.PointingHandCursor : Qt.ArrowCursor
                    onPressed: m => fv.itemPressed(cell.index, m, cellMouse)
                    onPositionChanged: m => fv.itemMoved(cell.index, m, cellMouse)
                    onReleased: m => fv.itemReleased(cell.index, m)
                    onClicked: m => fv.itemClicked(cell.index, m)
                    onDoubleClicked: m => fv.itemDoubleClicked(cell.index, m)
                }

                QQC2.CheckBox {
                    visible: Files.checkboxes && (cell.selected || cellMouse.containsMouse)
                    checked: cell.selected
                    x: frame.x + Kirigami.Units.smallSpacing
                    y: frame.y + Kirigami.Units.smallSpacing
                    z: 2
                    padding: 0
                    onClicked: {
                        fv.model.toggle(cell.index);
                        fv.anchorIndex = cell.index;
                    }
                    Accessible.name: i18n("Select %1", cell.model.name)
                }

                // icons: picture on top, name below
                ColumnLayout {
                    visible: !grid.tiles
                    anchors.fill: frame
                    anchors.margins: Kirigami.Units.smallSpacing
                    spacing: Kirigami.Units.smallSpacing
                    FileIcon {
                        size: Files.iconSize
                        iconName: cell.model.iconName
                        url: cell.model.targetUrl
                        modified: cell.model.modified
                        canPreview: cell.model.canPreview
                        isLink: cell.model.isLink
                        faded: cell.model.hidden || cell.cut
                        Layout.alignment: Qt.AlignHCenter
                        // a little hop when hovered
                        scale: cellMouse.pressed ? 0.96 : 1
                        Behavior on scale { NumberAnimation { duration: Style.fast; easing.type: Easing.OutCubic } }
                    }
                    QQC2.Label {
                        visible: !cell.renaming
                        text: Look.displayName(cell.model.name, cell.model.isDir)
                        textFormat: Text.PlainText
                        horizontalAlignment: Text.AlignHCenter
                        wrapMode: Text.Wrap
                        maximumLineCount: cell.selected ? 3 : 2
                        elide: Text.ElideRight
                        opacity: cell.model.hidden || cell.cut ? 0.6 : 1
                        Layout.fillWidth: true
                        Layout.alignment: Qt.AlignTop
                    }
                    RenameArea {
                        visible: cell.renaming
                        active: visible
                        fileName: cell.model.name
                        isDir: cell.model.isDir
                        fileUrl: cell.model.url.toString()
                        onDone: (u, t, c) => fv.finishRename(u, t, c)
                        horizontalAlignment: Text.AlignHCenter
                        Layout.fillWidth: true
                        Layout.alignment: Qt.AlignTop
                    }
                    QQC2.Label {
                        visible: fv.model.isSearch && !cell.renaming
                        text: cell.model.folder
                        textFormat: Text.PlainText
                        color: Style.subText
                        font: Kirigami.Theme.smallFont
                        horizontalAlignment: Text.AlignHCenter
                        elide: Text.ElideMiddle
                        Layout.fillWidth: true
                    }
                    Item { Layout.fillHeight: true }
                }

                // tiles: picture left, name, type and size right
                RowLayout {
                    visible: grid.tiles
                    anchors.fill: frame
                    anchors.margins: Kirigami.Units.smallSpacing * 2
                    spacing: Kirigami.Units.largeSpacing
                    FileIcon {
                        size: Kirigami.Units.iconSizes.large
                        iconName: cell.model.iconName
                        url: cell.model.targetUrl
                        modified: cell.model.modified
                        canPreview: cell.model.canPreview
                        isLink: cell.model.isLink
                        faded: cell.model.hidden || cell.cut
                        Layout.preferredWidth: size
                        Layout.preferredHeight: size
                    }
                    ColumnLayout {
                        spacing: 0
                        Layout.fillWidth: true
                        QQC2.Label {
                            visible: !cell.renaming
                            text: Look.displayName(cell.model.name, cell.model.isDir)
                            textFormat: Text.PlainText
                            elide: Text.ElideRight
                            opacity: cell.model.hidden || cell.cut ? 0.6 : 1
                            Layout.fillWidth: true
                        }
                        RenameArea {
                            visible: cell.renaming
                            active: visible
                            fileName: cell.model.name
                            isDir: cell.model.isDir
                            fileUrl: cell.model.url.toString()
                            onDone: (u, t, c) => fv.finishRename(u, t, c)
                            Layout.fillWidth: true
                        }
                        QQC2.Label {
                            text: fv.model.isSearch ? cell.model.folder : cell.model.typeText
                            color: Style.subText
                            font: Kirigami.Theme.smallFont
                            elide: Text.ElideRight
                            Layout.fillWidth: true
                        }
                        QQC2.Label {
                            text: cell.model.isDir ? cell.model.modifiedText : cell.model.sizeText
                            color: Style.subText
                            font: Kirigami.Theme.smallFont
                            elide: Text.ElideRight
                            Layout.fillWidth: true
                        }
                    }
                }
            }
        }
    }

    // ---- small pieces -------------------------------------------------------------------

    // a column title: click sorts, the line on the right resizes
    component HeaderCell: QQC2.AbstractButton {
        id: hc
        property string key: ""
        property bool alignRight: false
        signal resized(real width)
        signal resizeFinished()
        readonly property bool sorted: key !== "" && Files.sortKey === key
        height: parent ? parent.height : 0
        hoverEnabled: true
        onClicked: {
            if (key === "") return;
            if (sorted) Files.descending = !Files.descending;
            else {
                Files.sortKey = key;
                Files.descending = key === "modified" || key === "size";
            }
        }
        background: Rectangle {
            anchors.fill: parent
            anchors.topMargin: 2
            anchors.bottomMargin: 3
            radius: Style.radius - 1
            color: hc.down ? Style.navSelected : hc.hovered && hc.key !== "" ? Style.navHover : "transparent"
        }
        contentItem: RowLayout {
            spacing: Kirigami.Units.smallSpacing
            QQC2.Label {
                text: hc.text
                color: hc.sorted ? Style.text : Style.subText
                font: Kirigami.Theme.smallFont
                elide: Text.ElideRight
                horizontalAlignment: hc.alignRight ? Text.AlignRight : Text.AlignLeft
                Layout.fillWidth: true
                Layout.leftMargin: hc.alignRight ? 0 : Kirigami.Units.smallSpacing
            }
            Chevron {
                visible: hc.sorted
                direction: Files.descending ? "down" : "up"
                size: Kirigami.Units.iconSizes.small * 0.7
                Layout.rightMargin: Kirigami.Units.smallSpacing
            }
        }
        // resize handle at the left edge (the name column is not resized itself)
        MouseArea {
            visible: hc.key !== "name"
            width: 8
            x: -4
            height: parent.height
            cursorShape: Qt.SplitHCursor
            property real startX
            property real startW
            onPressed: m => {
                startX = mapToItem(null, m.x, 0).x;
                startW = hc.width;
            }
            onPositionChanged: m => {
                const dx = mapToItem(null, m.x, 0).x - startX;
                hc.resized(Math.max(Kirigami.Units.gridUnit * 4, startW - dx));
            }
            onReleased: hc.resizeFinished()
        }
    }

    // renaming in place: the name without extension is selected first
    component RenameField: QQC2.TextField {
        id: rf
        property bool active: false
        property string fileName
        property bool isDir
        // as text, the same as renamingUrl (a url property would give
        // "a%20b" for "a b", and the rename would never end)
        property string fileUrl
        property bool finished: false
        signal done(string url, string text, bool commit)
        function finish(commit) {
            if (finished) return;
            finished = true;
            done(fileUrl, text, commit);
        }
        function enter() {
            if (!fv.refuseName(fileUrl, text)) finish(true);
        }
        onActiveChanged: {
            if (!active) return;
            finished = false;
            text = fileName;
            forceActiveFocus();
            select(0, Files.baseNameLength(fileName, isDir));
        }
        onAccepted: enter()
        Keys.onEscapePressed: finish(false)
        // keys the field does not use (Right at the end, Up, Down, …) must not
        // reach the file list, it would move to another file mid-rename
        Keys.priority: Keys.AfterItem
        Keys.onPressed: e => {
            if (e.key === Qt.Key_Up || e.key === Qt.Key_Home) cursorPosition = 0;
            else if (e.key === Qt.Key_Down || e.key === Qt.Key_End) cursorPosition = length;
            if (e.key !== Qt.Key_Tab && e.key !== Qt.Key_Backtab) e.accepted = true;
        }
        onActiveFocusChanged: if (!activeFocus && active) finish(true)
        Accessible.name: i18n("New name")
    }

    // the same for icons and tiles: long names wrap instead of scrolling away
    component RenameArea: QQC2.TextArea {
        id: ra
        property bool active: false
        property string fileName
        property bool isDir
        // as text, the same as renamingUrl (a url property would give
        // "a%20b" for "a b", and the rename would never end)
        property string fileUrl
        property bool finished: false
        signal done(string url, string text, bool commit)
        function finish(commit) {
            if (finished) return;
            finished = true;
            done(fileUrl, text.replace(/[\r\n]+/g, ""), commit);
        }
        // between words where it can, like the name below the icon
        wrapMode: TextEdit.Wrap
        property int lastLength: 0
        onActiveChanged: {
            if (!active) return;
            finished = false;
            text = fileName;
            lastLength = length;
            forceActiveFocus();
            select(0, Files.baseNameLength(fileName, isDir));
        }
        // a name has no line breaks, also not pasted ones; the text area
        // takes Enter itself (the key handlers below come after it), so a
        // line break that only replaced the selection is Enter: done
        onTextChanged: {
            if (/[\r\n]/.test(text)) {
                const pos = cursorPosition;
                const clean = text.replace(/[\r\n]+/g, "");
                const enter = clean.length <= lastLength;
                text = clean;
                cursorPosition = Math.min(pos, length);
                if (enter && active) {
                    if (!fv.refuseName(fileUrl, clean)) finish(true);
                    return;
                }
            }
            lastLength = length;
        }
        Keys.onEscapePressed: finish(false)
        Keys.priority: Keys.AfterItem
        Keys.onPressed: e => {
            if (e.key === Qt.Key_Home) cursorPosition = 0;
            else if (e.key === Qt.Key_End) cursorPosition = length;
            if (e.key !== Qt.Key_Tab && e.key !== Qt.Key_Backtab) e.accepted = true;
        }
        onActiveFocusChanged: if (!activeFocus && active) finish(true)
        Accessible.name: i18n("New name")
    }

    component Cell: QQC2.Label {
        property bool alignRight: false
        textFormat: Text.PlainText
        height: parent ? parent.height : 0
        verticalAlignment: Text.AlignVCenter
        horizontalAlignment: alignRight ? Text.AlignRight : Text.AlignLeft
        leftPadding: Kirigami.Units.smallSpacing
        rightPadding: Kirigami.Units.largeSpacing
        color: Style.subText
        elide: Text.ElideRight
    }
}
