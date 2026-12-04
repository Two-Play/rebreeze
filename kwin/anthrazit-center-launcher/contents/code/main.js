// Anthrazit: zentriert den Anwendungsstarter (Kickoff) horizontal auf dem Bildschirm
// und setzt die Lautstärke-/Helligkeitsanzeige knapp über das Panel.
//
// Plasma öffnet Applet-Popups immer über ihrem Panel-Symbol. Sitzt der Starter
// in einer mittigen Gruppe (Windows-11-Stil), liegt das Menü daher etwas links
// der Mitte. Dieses Skript verschiebt große Applet-Popups, die ohnehin nahe der
// Bildschirmmitte aufgehen, exakt in die Mitte. Popups am Rand (Systemabschnitt,
// Uhr) bleiben unberührt.

const MIN_HEIGHT = 300;        // kleine Popups (Tooltips, Lautstärke …) ignorieren
const CENTER_ZONE = 0.15;      // nur Popups, deren Mitte < 15 % Bildschirmbreite von der Mitte entfernt ist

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
    if (!w.appletPopup || w.anthrazitTracked) return;
    w.anthrazitTracked = true;
    center(w);
    // Plasma setzt die Position beim erneuten Öffnen neu – dann wieder zentrieren
    w.frameGeometryChanged.connect(() => center(w));
}

// ---- Bildschirmanzeige (Lautstärke, Helligkeit …) knapp über das Panel -----
// Plasma setzt sie fest ins untere Drittel. Wirklich verschieben (nicht nur
// optisch), damit der Blur dahinter an der richtigen Stelle liegt.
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
    if (!w.onScreenDisplay || w.anthrazitOsdTracked) return;
    w.anthrazitOsdTracked = true;
    placeOsd(w);   // Einblenden macht der Effekt anthrazit-osd
    w.frameGeometryChanged.connect(() => placeOsd(w));
}

function trackAll(w) {
    track(w);
    trackOsd(w);
}

workspace.windowAdded.connect(trackAll);
workspace.windowList().forEach(trackAll);
