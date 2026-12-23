/*
    A unit converter, as in Windows 11: two values with their units; the
    one being typed is in bold, the other follows. A click on the other
    value types there instead. Keys: digits, the point, Backspace,
    Delete or Escape to clear, F9 for the sign (temperatures), Ctrl+C
    and Ctrl+V.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import ReBreeze.Calculator
import ReBreeze.Ui

Item {
    id: page

    required property string category
    readonly property var unitList: Units.units(category)
    // the units of the upper and the lower value
    property var unitIds: savedUnits()
    function savedUnits() {
        const saved = Config.units(category);
        const known = id => unitList.some(u => u.id === id);
        return saved.length === 2 && known(saved[0]) && known(saved[1]) ? saved : Units.defaultUnits(category);
    }
    // which value is typed: 0 the upper, 1 the lower
    property int active: 0
    // what is typed, in C notation ("12.5")
    property string typed: "0"
    readonly property bool signed: category === "temperature"

    readonly property string otherValue: Units.convert(category, unitIds[active], unitIds[1 - active], typed === "-" ? "0" : typed)
    function text(i) { return i === active ? Units.formatTyped(typed) : Units.format(otherValue); }
    readonly property string upperText: text(0)
    readonly property string lowerText: text(1)

    function setUnit(i, id) {
        const ids = unitIds.slice();
        ids[i] = id;
        unitIds = ids;
        Config.setUnits(category, ids[0], ids[1]);
    }
    function activate(i) {
        if (i === active) return;
        const v = otherValue;
        active = i;
        typed = v === "" ? "0" : v;
        // what fits the display: no more than 16 digits
        if (typed.replace(/[^0-9]/g, "").length > 16) typed = Units.parseNumber(Units.format(v)) || "0";
    }

    // ---- typing ---------------------------------------------------------------------
    function digit(d) {
        const digits = typed.replace(/[^0-9]/g, "").length;
        if (typed === "0") typed = d.toString();
        else if (typed === "-0") typed = "-" + d;
        else if (digits < 16) typed += d.toString();
    }
    function point() { if (typed.indexOf(".") < 0) typed += "."; }
    function backspace() {
        typed = typed.length > 1 ? typed.slice(0, -1) : "0";
        if (typed === "-") typed = "0";
    }
    function clear() { typed = "0"; }
    function negate() {
        if (!signed || typed === "0") return;
        typed = typed.startsWith("-") ? typed.substring(1) : "-" + typed;
    }
    // the result is the other value: the one that was converted
    function copy() { Units.copy(text(1 - active).split(Qt.locale().groupSeparator).join("")); }
    function paste() {
        const v = Units.parseNumber(Units.clipboardText());
        if (v === "" || (v.startsWith("-") && !signed)) return false;
        typed = v;
        return true;
    }
    // a key press: true if used
    function key(event) {
        if (event.modifiers & Qt.ControlModifier) {
            if (event.key === Qt.Key_C) { copy(); return true; }
            if (event.key === Qt.Key_V) { paste(); return true; }
            return false;
        }
        if (event.modifiers & (Qt.AltModifier | Qt.MetaModifier)) return false;
        switch (event.key) {
        case Qt.Key_Backspace: backspace(); return true;
        case Qt.Key_Delete:
        case Qt.Key_Escape: clear(); return true;
        case Qt.Key_F9: negate(); return true;
        }
        const t = event.text;
        if (t.length === 1 && t >= "0" && t <= "9") { digit(parseInt(t)); return true; }
        if (t === "." || t === ",") { point(); return true; }
        if (t === "-" && signed) { negate(); return true; }
        return false;
    }

    onCategoryChanged: {
        unitIds = savedUnits();
        active = 0;
        typed = "0";
    }

    // ---- layout ---------------------------------------------------------------------
    ColumnLayout {
        anchors.fill: parent
        anchors.leftMargin: Kirigami.Units.smallSpacing * 1.5
        anchors.rightMargin: Kirigami.Units.smallSpacing * 1.5
        anchors.bottomMargin: Kirigami.Units.smallSpacing * 1.5
        spacing: Kirigami.Units.smallSpacing

        Repeater {
            model: 2
            delegate: ColumnLayout {
                id: side
                required property int index
                readonly property bool isActive: page.active === index
                Layout.fillWidth: true
                Layout.leftMargin: Kirigami.Units.largeSpacing
                Layout.topMargin: index === 0 ? Kirigami.Units.largeSpacing : Kirigami.Units.gridUnit
                spacing: 2

                Text {
                    objectName: "value" + side.index
                    text: side.index === 0 ? page.upperText : page.lowerText
                    textFormat: Text.PlainText
                    color: Style.text
                    font.pixelSize: Kirigami.Units.gridUnit * (side.isActive ? 2.5 : 2.1)
                    font.weight: side.isActive ? Font.DemiBold : Font.Normal
                    fontSizeMode: Text.HorizontalFit
                    minimumPixelSize: Kirigami.Units.gridUnit * 0.9
                    font.features: { "tnum": 1 }
                    Layout.fillWidth: true
                    Layout.preferredHeight: Kirigami.Units.gridUnit * 3
                    verticalAlignment: Text.AlignVCenter
                    Accessible.role: Accessible.StaticText
                    Accessible.name: text
                    MouseArea {
                        anchors.fill: parent
                        cursorShape: side.isActive ? Qt.ArrowCursor : Qt.PointingHandCursor
                        onClicked: page.activate(side.index)
                    }
                }
                QQC2.ComboBox {
                    objectName: "unit" + side.index
                    model: page.unitList
                    textRole: "name"
                    valueRole: "id"
                    focusPolicy: Qt.NoFocus
                    currentIndex: page.unitList.findIndex(u => u.id === page.unitIds[side.index])
                    onActivated: page.setUnit(side.index, currentValue)
                    Layout.minimumWidth: Kirigami.Units.gridUnit * 10
                }
            }
        }

        Item { Layout.fillHeight: true; Layout.minimumHeight: Kirigami.Units.largeSpacing }

        GridLayout {
            id: keypad
            objectName: "keypad"
            Layout.fillWidth: true
            Layout.fillHeight: true
            Layout.preferredHeight: Kirigami.Units.gridUnit * 13
            Layout.maximumHeight: Kirigami.Units.gridUnit * 20
            columns: 3
            rowSpacing: 2
            columnSpacing: 2
            Repeater {
                model: [
                    { t: "", a: "" }, { t: "CE", a: "ce" }, { t: "⌫", a: "bs" },
                    { t: "7", a: "7" }, { t: "8", a: "8" }, { t: "9", a: "9" },
                    { t: "4", a: "4" }, { t: "5", a: "5" }, { t: "6", a: "6" },
                    { t: "1", a: "1" }, { t: "2", a: "2" }, { t: "3", a: "3" },
                    { t: "+/−", a: "neg" }, { t: "0", a: "0" }, { t: Units.decimalPoint(), a: "pt" }]
                delegate: CalcButton {
                    required property var modelData
                    objectName: "key:" + modelData.a
                    text: modelData.t
                    kind: modelData.a.length === 1 || modelData.a === "pt" || modelData.a === "neg" ? "digit" : "op"
                    opacity: modelData.a === "" || (modelData.a === "neg" && !page.signed) ? 0 : 1
                    enabled: opacity > 0
                    onClicked: {
                        const a = modelData.a;
                        if (a === "ce") page.clear();
                        else if (a === "bs") page.backspace();
                        else if (a === "neg") page.negate();
                        else if (a === "pt") page.point();
                        else page.digit(parseInt(a));
                    }
                }
            }
        }
    }
}
