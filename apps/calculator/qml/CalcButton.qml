/*
    A key of the calculator, as in Windows 11: digits on a lighter fill,
    operators and functions on a softer one, = in the accent colour, and
    flat keys (memory) without a fill until the pointer is over them. It
    never takes the keyboard focus, so typed keys always reach the
    calculator.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import ReBreeze.Ui

QQC2.AbstractButton {
    id: key

    // "digit", "op", "accent" (=) or "flat"
    property string kind: "op"
    // what a tool tip says (the name of a symbol and its key)
    property string tip: ""
    // a size of its own for the label (symbols that look small)
    property real textScale: 1
    readonly property bool lit: kind === "accent" || checked

    focusPolicy: Qt.NoFocus
    hoverEnabled: true
    Layout.fillWidth: true
    Layout.fillHeight: true
    Layout.minimumHeight: Kirigami.Units.gridUnit * 1.6
    implicitWidth: Kirigami.Units.gridUnit * 3
    implicitHeight: Kirigami.Units.gridUnit * 2.4
    Accessible.name: tip !== "" ? tip : text

    QQC2.ToolTip.text: tip
    QQC2.ToolTip.visible: hovered && tip !== ""
    QQC2.ToolTip.delay: Kirigami.Units.toolTipDelay * 2

    background: Rectangle {
        radius: Style.radius
        color: {
            if (key.lit) {
                const base = Style.accent;
                if (!key.enabled) return Style.alpha(base, 0.4);
                if (key.down) return Style.alpha(base, 0.8);
                return key.hovered ? (Style.dark ? Qt.lighter(base, 1.1) : Qt.darker(base, 1.08)) : base;
            }
            if (key.kind === "flat")
                return key.down ? Style.cardPressed : key.hovered && key.enabled ? Style.navHover : "transparent";
            const digit = key.kind === "digit";
            if (Style.dark) {
                const a = digit ? 0.085 : 0.045;
                return Qt.rgba(1, 1, 1, key.down ? a * 0.55 : key.hovered && key.enabled ? a + 0.035 : a);
            }
            const a = digit ? 0.92 : 0.5;
            if (key.down) return Qt.rgba(0.97, 0.97, 0.97, a * 0.6);
            return key.hovered && key.enabled ? Qt.rgba(0.975, 0.975, 0.975, digit ? 0.75 : 0.72) : Qt.rgba(1, 1, 1, a);
        }
        border.width: key.kind === "flat" ? 0 : 1
        border.color: key.lit ? Style.alpha(Style.accent, 0.6) : Style.cardBorder
        Behavior on color { ColorAnimation { duration: Style.fast } }
    }
    contentItem: Text {
        text: key.text
        textFormat: Text.PlainText
        horizontalAlignment: Text.AlignHCenter
        verticalAlignment: Text.AlignVCenter
        font.pointSize: Kirigami.Theme.defaultFont.pointSize * (key.kind === "digit" ? 1.35 : key.kind === "flat" ? 0.95 : 1.15) * key.textScale
        font.weight: key.kind === "digit" || key.kind === "accent" ? Font.DemiBold : Font.Normal
        color: key.lit ? Style.accentText : Style.text
        opacity: key.enabled ? 1 : 0.35
        elide: Text.ElideRight
    }
}
