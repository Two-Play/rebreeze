/*
    A line graph of the last minute. It scrolls on smoothly between two
    readings: the line is drawn one step wider than the graph and slides
    left until the next reading arrives, so there is no jump.

    values: main series (filled), values2: optional second series (line).
    autoScale: the top follows the largest value (rates); otherwise 0–maximum.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import QtQuick.Controls as QQC2
import org.kde.kirigami as Kirigami
import ReBreeze.TaskManager

Rectangle {
    id: graph

    property var values: []
    property var values2: []
    property color lineColor: Style.accent
    property color lineColor2: Style.text
    property real maximum: 100
    property bool autoScale: false
    // smallest top when scaling by itself (e.g. 100 KB/s)
    property real minimumTop: 1
    // dashed line at this value, < 0: none
    property real limit: -1
    property color limitColor: Kirigami.Theme.negativeTextColor
    // small graphs in the tabs: no grid, no frame, no labels
    property bool mini: false
    // text for the top value of an auto-scaled graph, e.g. a rate
    property var format: null

    readonly property real topValue: autoScale ? niceTop() : maximum
    readonly property int count: Math.max(values.length, values2.length)
    readonly property real step: count > 2 ? width / (count - 2) : width

    function niceTop() {
        let m = minimumTop;
        for (const v of values) m = Math.max(m, v);
        for (const v of values2) m = Math.max(m, v);
        m *= 1.1;
        // 1, 2, 5 × 10ⁿ
        const p = Math.pow(10, Math.floor(Math.log10(m)));
        for (const f of [1, 2, 5, 10]) if (f * p >= m) return f * p;
        return 10 * p;
    }

    radius: mini ? 3 : Style.radius
    color: Style.track
    border.color: mini ? "transparent" : Style.cardBorder
    clip: true

    onValuesChanged: canvas.requestPaint()
    onValues2Changed: canvas.requestPaint()
    onLimitChanged: canvas.requestPaint()
    onLineColorChanged: canvas.requestPaint()
    onTopValueChanged: canvas.requestPaint()

    // quiet grid: quarters (does not move)
    Repeater {
        model: graph.mini ? 0 : 3
        delegate: Rectangle {
            required property int index
            width: graph.width
            height: 1
            y: Math.round(graph.height * (index + 1) / 4)
            color: Qt.rgba(Style.text.r, Style.text.g, Style.text.b, 0.06)
        }
    }

    Canvas {
        id: canvas
        width: graph.width + graph.step
        height: graph.height
        onWidthChanged: requestPaint()
        onHeightChanged: requestPaint()
        // the new picture still looks like the old one at x = 0; then it slides
        onPainted: {
            scroll.stop();
            x = 0;
            scroll.restart();
        }
        NumberAnimation on x {
            id: scroll
            running: false
            from: 0
            to: -graph.step
            duration: System.interval
            easing.type: Easing.Linear
        }

        function line(ctx, v, h) {
            const yOf = val => h - Math.max(0, Math.min(graph.topValue, val)) / graph.topValue * (h - 2) - 1;
            for (let i = 0; i < v.length; ++i) {
                if (i === 0) ctx.moveTo(0, yOf(v[0]));
                else ctx.lineTo(i * graph.step, yOf(v[i]));
            }
        }

        onPaint: {
            const ctx = getContext("2d");
            ctx.reset();
            const h = height;
            const v = graph.values, v2 = graph.values2;
            if (graph.topValue <= 0) return;
            if (v.length >= 2) {
                const c = graph.lineColor;
                ctx.beginPath();
                line(ctx, v, h);
                ctx.lineTo((v.length - 1) * graph.step, h);
                ctx.lineTo(0, h);
                ctx.closePath();
                const grad = ctx.createLinearGradient(0, 0, 0, h);
                grad.addColorStop(0, Qt.rgba(c.r, c.g, c.b, graph.mini ? 0.38 : 0.32));
                grad.addColorStop(1, Qt.rgba(c.r, c.g, c.b, 0.04));
                ctx.fillStyle = grad;
                ctx.fill();
                ctx.beginPath();
                line(ctx, v, h);
                ctx.strokeStyle = c;
                ctx.lineWidth = graph.mini ? 1.2 : 1.6;
                ctx.lineJoin = "round";
                ctx.stroke();
            }
            if (v2.length >= 2) {
                const c2 = graph.lineColor2;
                ctx.beginPath();
                line(ctx, v2, h);
                ctx.setLineDash([5, 3]);
                ctx.strokeStyle = Qt.rgba(c2.r, c2.g, c2.b, 0.75);
                ctx.lineWidth = graph.mini ? 1 : 1.4;
                ctx.stroke();
                ctx.setLineDash([]);
            }
            if (graph.limit >= 0 && graph.limit <= graph.topValue) {
                const y = Math.round(h - graph.limit / graph.topValue * (h - 2) - 1) + 0.5;
                ctx.setLineDash([4, 4]);
                ctx.strokeStyle = graph.limitColor;
                ctx.lineWidth = 1;
                ctx.beginPath(); ctx.moveTo(0, y); ctx.lineTo(width, y); ctx.stroke();
                ctx.setLineDash([]);
            }
        }
    }

    QQC2.Label {
        visible: !graph.mini && graph.autoScale && graph.format !== null
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.margins: Kirigami.Units.smallSpacing
        text: graph.format ? graph.format(graph.topValue) : ""
        color: Style.subText
        font: Kirigami.Theme.smallFont
    }
}
