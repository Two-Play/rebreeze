/*
    Pen calibration of a pen display (Drawing tablet page), like the KDE
    tablet module: full screen on the display, the pen taps four
    crosshairs one after the other; from where the pen landed and where
    the crosshairs are, a correction is computed and given to KWin as the
    pen's calibration matrix (libinput's 3×3 matrix in the top left of a
    4×4 matrix, written row by row, as KWin stores it). Then all
    crosshairs are shown to check the result; without "Keep" the old
    calibration comes back after 30 seconds.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import ReBreeze.Settings
import ReBreeze.Ui

Window {
    id: root

    // the pen (InputDevices sysName); "" only computes (tests)
    required property string pen
    // the pen's current matrix as KWin gives it, and its mapping
    property string oldMatrix: ""
    property var outputArea: [0, 0, 1, 1]
    property var inputArea: [0, 0, 1, 1]
    signal finished()

    title: i18n("Pen calibration")
    color: Kirigami.Theme.backgroundColor
    visible: false

    // "collect": the targets one by one; "check": all, with the countdown
    property string phase: "collect"
    property int current: 0
    property var taps: []
    property var offsets: ({})
    property string result: ""
    property int countdown: 0
    readonly property real margin: Kirigami.Units.gridUnit * 4
    // the targets' centres, in the window
    readonly property var targets: [
        Qt.point(margin, margin), Qt.point(width - margin, margin),
        Qt.point(margin, height - margin), Qt.point(width - margin, height - margin)
    ]

    // ---- Matrices (3×3, rows) -------------------------------------------
    function parse(s) {
        const v = String(s || "").split(",").map(Number);
        if (v.length !== 16 || v.some(isNaN)) return [[1, 0, 0], [0, 1, 0], [0, 0, 1]];
        return [[v[0], v[1], v[2]], [v[4], v[5], v[6]], [v[8], v[9], v[10]]];
    }
    function serialize(m) {
        const n = x => String(Math.round(x * 1e6) / 1e6);
        return [m[0][0], m[0][1], m[0][2], 0, m[1][0], m[1][1], m[1][2], 0, m[2][0], m[2][1], m[2][2], 0, 0, 0, 0, 1].map(n).join(",");
    }
    function mul(a, b) {
        const r = [[0, 0, 0], [0, 0, 0], [0, 0, 0]];
        for (let i = 0; i < 3; ++i)
            for (let j = 0; j < 3; ++j)
                for (let k = 0; k < 3; ++k) r[i][j] += a[i][k] * b[k][j];
        return r;
    }
    // solves the 3×3 system n·x = b
    function solve(n, b) {
        const det = m => m[0][0] * (m[1][1] * m[2][2] - m[1][2] * m[2][1]) - m[0][1] * (m[1][0] * m[2][2] - m[1][2] * m[2][0]) + m[0][2] * (m[1][0] * m[2][1] - m[1][1] * m[2][0]);
        const d = det(n);
        if (Math.abs(d) < 1e-12) return null;
        const out = [];
        for (let c = 0; c < 3; ++c) {
            const m = n.map((row, i) => row.map((v, j) => j === c ? b[i] : v));
            out.push(det(m) / d);
        }
        return out;
    }
    // window position → the pen's normalised output coordinates
    function normalised(p) {
        const a = outputArea;
        return [((p.x / width) - a[0]) / a[2], ((p.y / height) - a[1]) / a[3]];
    }
    // the correction from where the pen landed to the targets (least squares)
    function correction(seen, wanted) {
        const n = [[0, 0, 0], [0, 0, 0], [0, 0, 0]];
        const bx = [0, 0, 0], by = [0, 0, 0];
        for (let i = 0; i < seen.length; ++i) {
            const r = [seen[i][0], seen[i][1], 1];
            for (let j = 0; j < 3; ++j) {
                for (let k = 0; k < 3; ++k) n[j][k] += r[j] * r[k];
                bx[j] += r[j] * wanted[i][0];
                by[j] += r[j] * wanted[i][1];
            }
        }
        const x = solve(n, bx), y = solve(n, by);
        return x && y ? [x, y, [0, 0, 1]] : null;
    }
    function compute() {
        const seen = taps.map(normalised);
        const wanted = targets.map(normalised);
        const c = correction(seen, wanted);
        if (!c) return "";
        // the calibration works before the tablet area is cut out: move the
        // correction there
        const ia = inputArea;
        const s = [[1 / ia[2], 0, -ia[0] / ia[2]], [0, 1 / ia[3], -ia[1] / ia[3]], [0, 0, 1]];
        const sInv = [[ia[2], 0, ia[0]], [0, ia[3], ia[1]], [0, 0, 1]];
        return serialize(mul(mul(mul(sInv, c), s), parse(oldMatrix)));
    }

    // ---- Steps -----------------------------------------------------------
    // a tap of the pen at p (window coordinates)
    function tap(p) {
        if (phase === "collect") {
            const t = targets[current];
            // far from the target: probably not meant
            if (Math.hypot(p.x - t.x, p.y - t.y) > Kirigami.Units.gridUnit * 6) return;
            taps = taps.concat([p]);
            current += 1;
            if (current === 4) {
                result = compute();
                if (result === "") { restart(); return; }
                if (pen !== "") InputDevices.set(pen, "calibrationMatrix", result);
                phase = "check";
                countdown = 30;
                tick.start();
            }
        } else {
            // how far from the nearest target the pen lands now
            let best = -1, dist = Infinity;
            targets.forEach((t, i) => { const d = Math.hypot(p.x - t.x, p.y - t.y); if (d < dist) { dist = d; best = i; } });
            if (best >= 0 && dist < Kirigami.Units.gridUnit * 6) {
                const o = Object.assign({}, offsets);
                o[best] = Qt.point(Math.round(p.x - targets[best].x), Math.round(p.y - targets[best].y));
                offsets = o;
            }
        }
    }
    function restart() {
        tick.stop();
        if (phase === "check" && pen !== "") InputDevices.set(pen, "calibrationMatrix", oldMatrix);
        phase = "collect";
        current = 0;
        taps = [];
        offsets = {};
        countdown = 0;
    }
    function keep() {
        tick.stop();
        countdown = 0;
        phase = "done";
        root.close();
    }
    function cancel() {
        if (phase === "check") restart();
        phase = "done";
        root.close();
    }
    onClosing: {
        if (phase === "check") restart();
        root.finished();
    }
    Timer {
        id: tick
        interval: 1000
        repeat: true
        onTriggered: {
            root.countdown -= 1;
            if (root.countdown <= 0) root.restart();
        }
    }
    Shortcut {
        sequence: "Escape"
        onActivated: root.cancel()
    }

    // the pen's taps; the mouse cannot calibrate a pen
    PointHandler {
        acceptedDevices: PointerDevice.Stylus
        onActiveChanged: if (active) root.tap(point.scenePosition)
    }

    Repeater {
        model: 4
        delegate: Item {
            id: target
            required property int index
            readonly property point at: root.targets[index]
            visible: root.phase === "check" || root.current === index
            x: at.x - width / 2
            y: at.y - height / 2
            width: Kirigami.Units.gridUnit * 3
            height: width
            // lines through the whole screen, for aiming
            Rectangle { x: -target.x; y: target.height / 2; width: root.width; height: 1; color: Kirigami.Theme.disabledTextColor; opacity: 0.4 }
            Rectangle { x: target.width / 2; y: -target.y; width: 1; height: root.height; color: Kirigami.Theme.disabledTextColor; opacity: 0.4 }
            // the crosshair: a ring with a cross
            Rectangle {
                anchors.fill: parent
                radius: width / 2
                color: "transparent"
                border.color: Kirigami.Theme.textColor
                border.width: 2
            }
            Rectangle { anchors.centerIn: parent; width: parent.width; height: 2; color: Kirigami.Theme.textColor }
            Rectangle { anchors.centerIn: parent; width: 2; height: parent.height; color: Kirigami.Theme.textColor }
            QQC2.Label {
                visible: root.offsets[target.index] !== undefined
                anchors.top: parent.bottom
                anchors.horizontalCenter: parent.horizontalCenter
                text: root.offsets[target.index] ? i18n("Off by %1, %2 px", root.offsets[target.index].x, root.offsets[target.index].y) : ""
            }
        }
    }

    ColumnLayout {
        anchors.centerIn: parent
        width: Math.min(root.width - root.margin * 4, Kirigami.Units.gridUnit * 30)
        spacing: Kirigami.Units.largeSpacing
        QQC2.Label {
            Layout.fillWidth: true
            horizontalAlignment: Text.AlignHCenter
            wrapMode: Text.Wrap
            font.pointSize: Kirigami.Theme.defaultFont.pointSize * 1.2
            text: root.phase === "collect"
                ? i18n("Tap the centre of the crosshair with the pen (%1 of 4).", root.current + 1)
                : i18np("Tap the crosshairs to check the result. Without “Keep”, the old calibration comes back in %1 second.",
                        "Tap the crosshairs to check the result. Without “Keep”, the old calibration comes back in %1 seconds.", root.countdown)
        }
        RowLayout {
            Layout.alignment: Qt.AlignHCenter
            spacing: Kirigami.Units.smallSpacing
            QQC2.Button {
                objectName: "keep"
                visible: root.phase === "check"
                text: i18n("Keep")
                icon.name: "dialog-ok-apply"
                onClicked: root.keep()
            }
            QQC2.Button {
                visible: root.phase === "check" || root.current > 0
                text: i18n("Start again")
                icon.name: "edit-redo"
                onClicked: root.restart()
            }
            QQC2.Button {
                text: i18n("Cancel")
                icon.name: "dialog-cancel"
                onClicked: root.cancel()
            }
        }
    }
}
