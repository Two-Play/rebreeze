// kwin/tests/windows/run.sh loads this into the nested KWin: every window as
// one line in KWin's log. DUMPTAG is replaced by the test.
var list = workspace.windowList();
for (var i = 0; i < list.length; ++i) {
    var w = list[i], g = w.frameGeometry;
    console.info("RBDUMP DUMPTAG caption=" + JSON.stringify(w.caption) + " x=" + Math.round(g.x) + " y=" + Math.round(g.y)
        + " w=" + Math.round(g.width) + " h=" + Math.round(g.height) + " active=" + (w === workspace.activeWindow ? 1 : 0)
        + " max=" + Number(w.maximizeMode) + " min=" + (w.minimized ? 1 : 0) + " output=" + (w.output ? w.output.name : "")
        + " desktop=" + (w.desktops.length ? w.desktops[0].x11DesktopNumber : 0));
}
console.info("RBDUMP DUMPTAG end");
