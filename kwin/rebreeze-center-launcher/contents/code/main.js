// ReBreeze: centers the application launcher (Kickoff) horizontally on the screen
// and places the volume/brightness display just above the panel.
//
// Plasma always opens applet popups above their panel icon. If the launcher sits in
// a centered group (Windows 11 style), the menu therefore sits slightly left of the
// center. This script moves large applet popups that open near the screen center
// exactly to the center. Popups at the edge (system tray, clock) are left untouched.

const MIN_HEIGHT = 300;        // ignore small popups (tooltips, volume …)
const CENTER_ZONE = 0.15;      // only popups whose center is less than 15 % of the screen width away from the screen center

function shouldCenter(w) {
    if (!w.appletPopup) return false;
    const o = w.output.geometry;
    const g = w.frameGeometry;
    const popupCenter = g.x + g.width / 2;
    const screenCenter = o.x + o.width / 2;
    return g.height >= MIN_HEIGHT && Math.abs(popupCenter - screenCenter) < o.width * CENTER_ZONE;
}

function center(w) {
    if (!shouldCenter(w)) return;
    const o = w.output.geometry;
    const g = w.frameGeometry;
    const x = Math.round(o.x + (o.width - g.width) / 2);
    if (Math.abs(g.x - x) > 1) {
        w.frameGeometry = { x: x, y: g.y, width: g.width, height: g.height };
    }
}

function track(w) {
    if (!w.appletPopup || w.rebreezeTracked) return;
    w.rebreezeTracked = true;
    center(w);
    // Plasma resets the position when reopened – then center again
    w.frameGeometryChanged.connect(() => center(w));
}

// ---- On-screen display (volume, brightness …) just above the panel -----
// Plasma places it fixed in the lower third. Move it for real (not just visually)
// so that the blur behind it sits in the right place.
const OSD_GAP = 12;

function panelTop(w) {
    const o = w.output.geometry;
    const bottom = o.y + o.height;
    let top = bottom;
    for (const d of workspace.windowList()) {
        if (!d.dock || d.output !== w.output) continue;
        const g = d.frameGeometry;
        if (g.y + g.height >= bottom - 24 && g.height < 200 && g.y < top) top = g.y;
    }
    return top;
}

function osdRest(w) {
    const g = w.frameGeometry;
    const o = w.output.geometry;
    return {
        x: Math.round(o.x + (o.width - g.width) / 2),
        y: Math.round(panelTop(w) - OSD_GAP - g.height),
        width: g.width,
        height: g.height
    };
}

function placeOsd(w) {
    const g = w.frameGeometry;
    const r = osdRest(w);
    if (Math.abs(g.x - r.x) > 1 || Math.abs(g.y - r.y) > 1) w.frameGeometry = r;
}

function trackOsd(w) {
    if (!w.onScreenDisplay || w.rebreezeOsdTracked) return;
    w.rebreezeOsdTracked = true;
    placeOsd(w);   // fading in is handled by the rebreeze-osd effect
    w.frameGeometryChanged.connect(() => placeOsd(w));
}

function trackAll(w) {
    track(w);
    trackOsd(w);
}

workspace.windowAdded.connect(trackAll);
workspace.windowList().forEach(trackAll);
