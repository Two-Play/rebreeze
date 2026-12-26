/*
    ReBreeze snap layouts (docs/windows.md).

    - Meta+Z: a flyout with the layouts this screen offers; choosing an
      area puts the active window there.
    - Dragging a window to the top edge: the same layouts as a bar.
    - After that the other windows are offered for the areas that are
      still empty ("snap assist").
    - Dragging a placed window away gives it its old size back; resizing
      it moves the edge of its neighbours along.

    How it is built, and why:
    - The windows are placed through KWin's scripting interface
      (frameGeometry); the areas are fractions of the screen's usable area
      (clientArea, so panels are left free). KWin's own tiles are not
      used: the quick tiles know no thirds, and the custom tiles are the
      user's own layout, which this must not rewrite.
    - The flyout and the assist need the keyboard. A script's own windows
      get no key events from KWin, so this is an effect with a scene of
      its own (SceneEffect): while it shows, it has keyboard and pointer,
      and its scene shows the desktop as it is (Scene.qml).
    - While a window is dragged the pointer belongs to the move and no
      scene can be shown, so the bar is a plain window without input and
      this file follows the pointer itself (TopBar.qml).

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import org.kde.kwin as KWinComponents
import "../code/layouts.js" as Layouts

KWinComponents.SceneEffect {
    id: effect

    visible: false
    delegate: Scene {
        snap: effect
    }

    // ---- settings (kwinrc, [Effect-rebreeze-snap]) ---------------------------------
    readonly property bool topBarEnabled: configuration.TopBar === undefined ? true : configuration.TopBar
    readonly property bool assistEnabled: configuration.Assist === undefined ? true : configuration.Assist
    readonly property int gap: Math.max(0, Math.min(32, configuration.Gap === undefined ? 0 : configuration.Gap))

    // ---- what the scene shows --------------------------------------------------------
    // "" (hidden), "picker" (the flyout) or "assist"
    property string mode: ""
    // the screen the flyout or the assist is on
    property var screen: null
    // the keyboard is in use: show the focus ring
    property bool keyboardUsed: false

    // the flyout
    property var target: null           // the window it is for
    property var pickerLayouts: []
    property int pickLayout: -1
    property int pickZone: -1
    property bool digitTyped: false     // a digit chose the layout, the next one chooses the area

    // the assist
    property string assistLayout: ""
    property var assistZones: []        // the areas still empty: { zone, rect } (rect in global pixels)
    property var assistCandidates: []   // the windows on offer
    property int assistCurrent: 0
    property int assistColumns: 1       // set by the scene, for the arrow keys

    // ---- what is remembered about the windows ---------------------------------------
    // by internalId: { layout, zone, output, desktop, rect, area, restore }
    property var snapped: ({})
    // by internalId: the last geometry while the window was neither placed, tiled nor maximised
    property var floating: ({})
    // the window that is dragged, and the screen the bar is on
    property var dragging: null
    property var barOutput: null

    function idOf(w) {
        return String(w.internalId);
    }
    function rectOf(g) {
        return { x: Math.round(g.x), y: Math.round(g.y), width: Math.round(g.width), height: Math.round(g.height) };
    }
    function areaOf(output) {
        return rectOf(KWinComponents.Workspace.clientArea(KWinComponents.Workspace.MaximizeArea, output,
                                                         KWinComponents.Workspace.currentDesktop));
    }
    function isMaximized(w) {
        // KWin.MaximizeMode: 0 is "not maximised"
        return Number(w.maximizeMode) !== 0;
    }
    function canSnap(w) {
        return w && !w.deleted && w.normalWindow && w.managed && w.moveable && w.resizeable && !w.fullScreen;
    }
    function onCurrentDesktop(w) {
        if (w.onAllDesktops) {
            return true;
        }
        const current = KWinComponents.Workspace.currentDesktop.id;
        for (let i = 0; i < w.desktops.length; ++i) {
            if (w.desktops[i].id === current) {
                return true;
            }
        }
        return false;
    }
    function near(a, b) {
        return Math.abs(a.x - b.x) <= 8 && Math.abs(a.y - b.y) <= 8
            && Math.abs(a.width - b.width) <= 8 && Math.abs(a.height - b.height) <= 8;
    }

    // ---- placing ------------------------------------------------------------------------
    function snap(w, output, layoutId, zoneIndex) {
        if (!canSnap(w) || !output) {
            return false;
        }
        const area = areaOf(output);
        const layout = Layouts.layoutById(area.width, area.height, layoutId);
        if (!layout || zoneIndex < 0 || zoneIndex >= layout.zones.length) {
            return false;
        }
        const id = idOf(w);
        const rect = Layouts.zoneRect(area, layout.zones[zoneIndex], gap);
        // the size to give back when it is dragged away: where it was before it was
        // placed, tiled or maximised
        let restore = snapped[id] ? snapped[id].restore : null;
        if (!restore) {
            restore = (isMaximized(w) || w.tile) ? floating[id] : rectOf(w.frameGeometry);
        }
        if (!restore) {
            restore = { x: area.x + Math.round(area.width * 0.2), y: area.y + Math.round(area.height * 0.15),
                        width: Math.round(area.width * 0.6), height: Math.round(area.height * 0.7) };
        }
        // one window per area: the one that was there keeps its place but is no longer "placed"
        if (w.tile) {
            w.tile.unmanage(w);
        }
        if (isMaximized(w)) {
            w.setMaximize(false, false);
        }
        if (w.minimized) {
            w.minimized = false;
        }
        snapped[id] = { layout: layoutId, zone: zoneIndex, output: output.name,
                        desktop: KWinComponents.Workspace.currentDesktop.id, rect: rect, area: area, restore: restore };
        w.frameGeometry = Qt.rect(rect.x, rect.y, rect.width, rect.height);
        KWinComponents.Workspace.activeWindow = w;
        return true;
    }

    function forget(id) {
        delete snapped[id];
        delete floating[id];
    }

    // the placed windows of one layout on one screen and desktop, without "except"
    function group(state, except) {
        const list = [];
        const windows = KWinComponents.Workspace.stackingOrder;
        for (let i = 0; i < windows.length; ++i) {
            const w = windows[i];
            const s = snapped[idOf(w)];
            if (s && w !== except && !w.deleted && s.layout === state.layout && s.output === state.output
                && s.desktop === state.desktop) {
                list.push(w);
            }
        }
        return list;
    }

    // ---- the flyout -----------------------------------------------------------------------
    function openPicker() {
        if (visible) {
            dismiss();
            return;
        }
        // the active window; when the desktop or a panel has the focus, the topmost window
        let w = KWinComponents.Workspace.activeWindow;
        if (!canSnap(w)) {
            w = null;
            const windows = KWinComponents.Workspace.stackingOrder;
            for (let i = windows.length - 1; i >= 0 && !w; --i) {
                if (canSnap(windows[i]) && !windows[i].minimized && onCurrentDesktop(windows[i])) {
                    w = windows[i];
                }
            }
        }
        if (!w) {
            return;
        }
        const area = areaOf(w.output);
        target = w;
        screen = w.output;
        pickerLayouts = Layouts.layoutsFor(area.width, area.height);
        pickLayout = 0;
        pickZone = 0;
        digitTyped = false;
        keyboardUsed = true;
        mode = "picker";
        visible = true;
    }

    function pick(layoutIndex, zoneIndex) {
        const w = target, output = screen;
        const layout = pickerLayouts[layoutIndex];
        if (!layout || !snap(w, output, layout.id, zoneIndex)) {
            dismiss();
            return;
        }
        startAssist(w, output, layout.id);
    }

    function dismiss() {
        mode = "";
        visible = false;
        target = null;
        assistZones = [];
        assistCandidates = [];
    }

    // ---- the assist --------------------------------------------------------------------------
    function startAssist(w, output, layoutId) {
        const state = snapped[idOf(w)];
        const area = areaOf(output);
        const layout = Layouts.layoutById(area.width, area.height, layoutId);
        if (!assistEnabled || !state || !layout) {
            dismiss();
            return;
        }
        // areas that already hold a window that is still where it was put
        const taken = {};
        taken[state.zone] = true;
        const placed = group(state, w);
        for (let i = 0; i < placed.length; ++i) {
            const s = snapped[idOf(placed[i])];
            if (!placed[i].minimized && near(rectOf(placed[i].frameGeometry), s.rect)) {
                taken[s.zone] = true;
            }
        }
        const zones = [];
        for (let z = 0; z < layout.zones.length; ++z) {
            if (!taken[z]) {
                zones.push({ zone: z, rect: Layouts.zoneRect(area, layout.zones[z], gap) });
            }
        }
        // the other windows of this desktop, the one used last first
        const candidates = [];
        const windows = KWinComponents.Workspace.stackingOrder;
        for (let i = windows.length - 1; i >= 0; --i) {
            const c = windows[i];
            if (c === w || !canSnap(c) || c.skipSwitcher || !onCurrentDesktop(c)) {
                continue;
            }
            const s = snapped[idOf(c)];
            if (s && s.layout === state.layout && s.output === state.output && s.desktop === state.desktop && taken[s.zone]) {
                continue;
            }
            candidates.push(c);
        }
        if (zones.length === 0 || candidates.length === 0) {
            dismiss();
            return;
        }
        screen = output;
        assistLayout = layoutId;
        assistZones = zones;
        assistCandidates = candidates;
        assistCurrent = 0;
        mode = "assist";
        visible = true;
    }

    function assistPick(w) {
        if (mode !== "assist" || assistZones.length === 0 || !w) {
            return;
        }
        snap(w, screen, assistLayout, assistZones[0].zone);
        const zones = assistZones.slice(1);
        const candidates = assistCandidates.filter(c => c !== w && !c.deleted);
        if (zones.length === 0 || candidates.length === 0) {
            dismiss();
            return;
        }
        assistZones = zones;
        assistCandidates = candidates;
        assistCurrent = 0;
    }

    // ---- the keyboard (the scene passes every key on) ---------------------------------
    function keyPressed(event) {
        event.accepted = true;
        if (event.key === Qt.Key_Escape) {
            dismiss();
        } else if (mode === "picker") {
            pickerKey(event);
        } else if (mode === "assist") {
            assistKey(event);
        }
    }

    // the centre of an area in a grid of unit tiles one unit apart
    function zoneCentre(layoutIndex, zoneIndex) {
        const columns = Layouts.columnsFor(pickerLayouts.length);
        const z = pickerLayouts[layoutIndex].zones[zoneIndex];
        return { x: (layoutIndex % columns) * 1.25 + z.x + z.w / 2, y: Math.floor(layoutIndex / columns) * 1.25 + z.y + z.h / 2 };
    }
    function pickerMove(dx, dy) {
        if (pickLayout < 0) {
            pickLayout = 0;
            pickZone = 0;
            return;
        }
        const from = zoneCentre(pickLayout, pickZone);
        let best = null, bestScore = 0;
        for (let l = 0; l < pickerLayouts.length; ++l) {
            for (let z = 0; z < pickerLayouts[l].zones.length; ++z) {
                const c = zoneCentre(l, z);
                const along = (c.x - from.x) * dx + (c.y - from.y) * dy;
                const across = Math.abs((c.x - from.x) * dy) + Math.abs((c.y - from.y) * dx);
                if (along <= 0.01) {
                    continue;
                }
                const score = along + 2.5 * across;
                if (!best || score < bestScore) {
                    best = { l: l, z: z };
                    bestScore = score;
                }
            }
        }
        if (best) {
            pickLayout = best.l;
            pickZone = best.z;
        }
    }
    function pickerStep(step) {
        let l = Math.max(0, pickLayout), z = pickZone + step;
        if (z >= pickerLayouts[l].zones.length) {
            l = (l + 1) % pickerLayouts.length;
            z = 0;
        } else if (z < 0) {
            l = (l + pickerLayouts.length - 1) % pickerLayouts.length;
            z = pickerLayouts[l].zones.length - 1;
        }
        pickLayout = l;
        pickZone = z;
    }
    function pickerKey(event) {
        keyboardUsed = true;
        switch (event.key) {
        case Qt.Key_Left: pickerMove(-1, 0); break;
        case Qt.Key_Right: pickerMove(1, 0); break;
        case Qt.Key_Up: pickerMove(0, -1); break;
        case Qt.Key_Down: pickerMove(0, 1); break;
        case Qt.Key_Tab: pickerStep(event.modifiers & Qt.ShiftModifier ? -1 : 1); break;
        case Qt.Key_Backtab: pickerStep(-1); break;
        case Qt.Key_Return:
        case Qt.Key_Enter:
        case Qt.Key_Space:
            if (pickLayout >= 0) {
                pick(pickLayout, pickZone);
            }
            break;
        default:
            // digits: the first one chooses the layout, the second one the area in it
            if (event.key >= Qt.Key_1 && event.key <= Qt.Key_9) {
                const n = event.key - Qt.Key_1;
                if (!digitTyped) {
                    if (n < pickerLayouts.length) {
                        pickLayout = n;
                        pickZone = 0;
                        digitTyped = true;
                    }
                } else if (n < pickerLayouts[pickLayout].zones.length) {
                    pick(pickLayout, n);
                }
            }
        }
    }
    function assistKey(event) {
        keyboardUsed = true;
        const n = assistCandidates.length;
        let i = assistCurrent;
        switch (event.key) {
        case Qt.Key_Left: i -= 1; break;
        case Qt.Key_Right: i += 1; break;
        case Qt.Key_Up: i -= assistColumns; break;
        case Qt.Key_Down: i += assistColumns; break;
        case Qt.Key_Tab: i = (i + (event.modifiers & Qt.ShiftModifier ? n - 1 : 1)) % n; break;
        case Qt.Key_Backtab: i = (i + n - 1) % n; break;
        case Qt.Key_Home: i = 0; break;
        case Qt.Key_End: i = n - 1; break;
        case Qt.Key_Return:
        case Qt.Key_Enter:
        case Qt.Key_Space:
            assistPick(assistCandidates[assistCurrent]);
            return;
        }
        if (i >= 0 && i < n) {
            assistCurrent = i;
        }
    }

    // ---- dragging: the bar at the top edge, and the old size when dragged away ------
    function dragStarted(w) {
        dragging = canSnap(w) ? w : null;
        barOutput = null;
        bar.shown = false;
    }

    function dragMoved() {
        const w = dragging;
        if (!w || !topBarEnabled) {
            return;
        }
        const c = KWinComponents.Workspace.cursorPos;
        const output = KWinComponents.Workspace.screenAt(c);
        if (!output) {
            return;
        }
        if (output !== barOutput) {
            barOutput = output;
            bar.area = Qt.rect(0, 0, 0, 0);
        }
        const area = areaOf(output);
        if (bar.area.x !== area.x || bar.area.y !== area.y || bar.area.width !== area.width || bar.area.height !== area.height) {
            bar.area = Qt.rect(area.x, area.y, area.width, area.height);
            bar.layouts = Layouts.layoutsFor(area.width, area.height);
        }
        let show;
        if (bar.shown) {
            // open: it stays while the pointer is on it or just beside it
            const g = bar.geometry;
            show = c.y <= g.y + g.height + 28 && c.x >= g.x - 48 && c.x <= g.x + g.width + 48;
        } else {
            // closed: it opens when the window is dragged up to the middle of the top edge
            show = c.y <= area.y + 56 && Math.abs(c.x - (area.x + area.width / 2)) <= area.width * 0.3;
        }
        bar.shown = show;
        const h = show ? bar.hit(c.x, c.y) : null;
        if (h) {
            bar.currentLayout = h.layout;
            bar.currentZone = h.zone;
            const r = Layouts.zoneRect(area, bar.layouts[h.layout].zones[h.zone], gap);
            bar.target = Qt.rect(r.x, r.y, r.width, r.height);
        } else {
            bar.currentLayout = -1;
            bar.currentZone = -1;
            bar.target = Qt.rect(0, 0, 0, 0);
        }
    }

    function dragFinished(w) {
        if (dragging !== w) {
            return;
        }
        const output = barOutput;
        const layout = bar.shown && bar.currentLayout >= 0 ? bar.layouts[bar.currentLayout] : null;
        const zone = bar.currentZone;
        dragging = null;
        bar.shown = false;
        bar.currentLayout = -1;
        bar.currentZone = -1;
        bar.target = Qt.rect(0, 0, 0, 0);
        if (layout && snap(w, output, layout.id, zone)) {
            // not from inside KWin's own end of the move
            Qt.callLater(startAssist, w, output, layout.id);
        }
    }

    // a placed window is dragged: it leaves its area and gets its old size back, under
    // the pointer at the same share of its width as before (as KWin does for its tiles)
    function release(w) {
        const id = idOf(w);
        const state = snapped[id];
        if (!state) {
            return;
        }
        delete snapped[id];
        const c = KWinComponents.Workspace.cursorPos;
        const f = w.frameGeometry;
        const r = state.restore;
        const fx = Math.max(0, Math.min(1, (c.x - f.x) / Math.max(1, f.width)));
        const fy = Math.max(0, Math.min(1, (c.y - f.y) / Math.max(1, f.height)));
        floating[id] = r;
        w.frameGeometry = Qt.rect(Math.round(c.x - r.width * fx), Math.round(c.y - r.height * fy), r.width, r.height);
    }

    // a placed window was resized: the windows it touched follow its edge
    function resized(w, before) {
        const state = snapped[idOf(w)];
        if (!state) {
            return;
        }
        const after = rectOf(w.frameGeometry);
        const others = group(state, w);
        const rects = others.map(o => snapped[idOf(o)].rect);
        const next = Layouts.followResize(before, after, rects, 2, 160);
        for (let i = 0; i < others.length; ++i) {
            if (next[i] !== rects[i]) {
                snapped[idOf(others[i])].rect = next[i];
                others[i].frameGeometry = Qt.rect(next[i].x, next[i].y, next[i].width, next[i].height);
            }
        }
        state.rect = after;
    }

    // the usable area changed (a screen was added, removed or resized): the placed
    // windows keep their share of it
    function reflow() {
        const windows = KWinComponents.Workspace.stackingOrder;
        const outputs = KWinComponents.Workspace.screens;
        for (let i = 0; i < windows.length; ++i) {
            const w = windows[i];
            const state = snapped[idOf(w)];
            if (!state || w.deleted) {
                continue;
            }
            let output = null;
            for (let o = 0; o < outputs.length; ++o) {
                if (outputs[o].name === state.output) {
                    output = outputs[o];
                }
            }
            if (!output) {
                // its screen is gone: KWin moves the window, it is no longer placed
                delete snapped[idOf(w)];
                continue;
            }
            const area = areaOf(output);
            const old = state.area;
            if (area.x === old.x && area.y === old.y && area.width === old.width && area.height === old.height) {
                continue;
            }
            state.rect = Layouts.moveToArea(state.rect, old, area);
            state.area = area;
            if (!isMaximized(w) && !w.fullScreen && !w.minimized) {
                w.frameGeometry = Qt.rect(state.rect.x, state.rect.y, state.rect.width, state.rect.height);
            }
        }
    }

    KWinComponents.ShortcutHandler {
        name: "ReBreeze Snap Layouts"
        text: i18nd("rebreeze-windows", "Snap layouts")
        sequence: "Meta+Z"
        onActivated: effect.openPicker()
    }

    TopBar {
        id: bar
    }

    Connections {
        target: KWinComponents.Workspace
        enabled: effect.dragging !== null
        function onCursorPosChanged() {
            effect.dragMoved();
        }
    }
    Connections {
        target: KWinComponents.Workspace
        function onVirtualScreenGeometryChanged() {
            effect.reflow();
        }
        function onScreensChanged() {
            effect.reflow();
        }
        function onCurrentDesktopChanged() {
            if (effect.visible) {
                effect.dismiss();
            }
        }
    }

    // one watcher per window, gone with the window and with the effect
    Instantiator {
        model: KWinComponents.WindowModel {}
        delegate: Connections {
            id: watcher
            required property var window
            readonly property string windowId: String(window.internalId)
            property var resizeFrom: null
            property bool maximizing: false
            target: window

            function onInteractiveMoveResizeStarted() {
                if (window.move) {
                    effect.dragStarted(window);
                } else if (window.resize && effect.snapped[windowId]) {
                    resizeFrom = effect.snapped[windowId].rect;
                }
            }
            function onInteractiveMoveResizeStepped(geometry) {
                if (window.move && effect.snapped[windowId]) {
                    effect.release(window);
                }
            }
            function onInteractiveMoveResizeFinished() {
                if (resizeFrom) {
                    const before = resizeFrom;
                    resizeFrom = null;
                    effect.resized(window, before);
                } else {
                    effect.dragFinished(window);
                }
            }
            // while a window is being maximised its geometry can change before its
            // "maximised" state does: that geometry is not its floating one
            function onMaximizedAboutToChange(mode) {
                maximizing = mode !== 0;
            }
            function onMaximizedChanged() {
                maximizing = false;
            }
            function onFrameGeometryChanged(oldGeometry) {
                if (effect.snapped[windowId]) {
                    // KWin tiled it itself (Meta+arrow, a screen edge): that takes over
                    if (window.tile && !window.move && !window.resize) {
                        effect.floating[windowId] = effect.snapped[windowId].restore;
                        delete effect.snapped[windowId];
                    }
                    return;
                }
                if (window.normalWindow && !window.tile && !window.fullScreen && !maximizing && !effect.isMaximized(window)) {
                    effect.floating[windowId] = effect.rectOf(window.frameGeometry);
                }
            }
            function onFullScreenChanged() {
                if (window.fullScreen) {
                    delete effect.snapped[windowId];
                }
            }
            Component.onDestruction: effect.forget(windowId)
        }
    }
}
