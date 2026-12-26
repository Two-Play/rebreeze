/*
    The calculator in one of its three modes, laid out like the Windows
    11 calculator: the display on top; in Programmer mode the number in
    all four bases below it; the angle unit, F-E and the function menus
    (Scientific) or the word size and the bit menus (Programmer); the
    memory keys; and the keypad, which grows with the window.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import ReBreeze.Calculator
import ReBreeze.Ui
import ReBreeze.Ui.Native as Native

Item {
    id: page

    readonly property int mode: Calc.mode
    readonly property bool scientific: mode === 1
    readonly property bool programmer: mode === 2
    // 2nd: the second function of the keys in Scientific mode
    property bool second: false
    // the memory is shown beside the calculator (wide window)
    property bool panelDocked: false
    signal memoryListRequested()

    readonly property alias display: display
    readonly property alias keypad: keypad
    readonly property alias menu: menu

    onModeChanged: second = false

    // ---- what a key does ----------------------------------------------------------
    function act(a) {
        const colon = a.indexOf(":");
        const kind = colon < 0 ? a : a.substring(0, colon);
        const arg = colon < 0 ? "" : a.substring(colon + 1);
        switch (kind) {
        case "d": return Calc.digit(parseInt(arg, 16));
        case "pt": return Calc.point();
        case "op": return Calc.binary(arg);
        case "fn": return Calc.unary(arg);
        case "c": return Calc.constant(arg);
        case "eq": return Calc.equals();
        case "clr": return Calc.clear();
        case "ce": return Calc.clearEntry();
        case "bs": return Calc.backspace();
        case "neg": return Calc.negate();
        case "pct": return Calc.percent();
        case "open": return Calc.openBracket();
        case "close": return Calc.closeBracket();
        case "2nd": page.second = !page.second; return;
        case "shift": Calc.shiftMode = parseInt(arg); return;
        }
    }
    // after an error only what starts again works
    function keyEnabled(a) {
        // (radix and mode named: the binding follows them)
        if (a.startsWith("d:")) return Calc.radix > 0 && Calc.mode >= 0 && Calc.digitAllowed(parseInt(a.substring(2), 16));
        if (a === "pt") return !programmer;
        if (Calc.error) return a === "clr" || a === "ce" || a === "bs" || a === "2nd";
        if (a === "close") return Calc.openBrackets > 0;
        return true;
    }

    function k(t, a, kind, tip) { return { t: t, a: a, kind: kind || "op", tip: tip || "" }; }
    function digitKey(n) { return k(n.toString(16).toUpperCase(), "d:" + n.toString(16), "digit"); }
    readonly property var keys: {
        const back = k("⌫", "bs", "op", i18n("Backspace"));
        const div = k("÷", "op:div", "op", i18n("Divide"));
        const mul = k("×", "op:mul", "op", i18n("Multiply"));
        const sub = k("−", "op:sub", "op", i18n("Subtract"));
        const add = k("+", "op:add", "op", i18n("Add"));
        const neg = k("+/−", "neg", "digit", i18n("Positive or negative (F9)"));
        const pt = k(Units.decimalPoint(), "pt", "digit", i18n("Decimal point"));
        const eq = k("=", "eq", "accent", i18n("Equals (Enter)"));
        const clr = k("C", "clr", "op", i18n("Clear (Esc)"));
        const small = n => String(n).split("").map(c => "₀₁₂₃₄₅₆₇₈₉"[c]).join("");
        const open = k(Calc.openBrackets > 0 ? "(" + small(Calc.openBrackets) : "(", "open", "op", i18n("Opening bracket"));
        const close = k(")", "close", "op", i18n("Closing bracket"));
        const d = n => digitKey(n);
        if (programmer) {
            return [
                d(10), k("<<", "op:lsh", "op", Calc.shiftMode === 2 ? i18n("Rotate left") : i18n("Shift left")),
                k(">>", "op:rsh", "op", Calc.shiftMode === 2 ? i18n("Rotate right") : i18n("Shift right")), clr, back,
                d(11), open, close, k("%", "op:mod", "op", i18n("Remainder")), div,
                d(12), d(7), d(8), d(9), mul,
                d(13), d(4), d(5), d(6), sub,
                d(14), d(1), d(2), d(3), add,
                d(15), neg, d(0), pt, eq];
        }
        if (scientific) {
            const s = page.second;
            return [
                k("2ⁿᵈ", "2nd", "op", i18n("Second functions")), k("π", "c:pi", "op", i18n("Pi")), k("e", "c:e", "op", i18n("Euler's number")), clr, back,
                s ? k("x³", "fn:cube", "op", i18n("Cube")) : k("x²", "fn:sqr", "op", i18n("Square")),
                k("¹/ₓ", "fn:inv", "op", i18n("Reciprocal")), k("|x|", "fn:abs", "op", i18n("Absolute value")),
                k("exp", "op:exp", "op", i18n("Times ten to the power of")), k("mod", "op:mod", "op", i18n("Remainder")),
                s ? k("∛x", "fn:cbrt", "op", i18n("Cube root")) : k("²√x", "fn:sqrt", "op", i18n("Square root")),
                open, close, k("n!", "fn:fact", "op", i18n("Factorial")), div,
                s ? k("ʸ√x", "op:root", "op", i18n("y-th root of x")) : k("xʸ", "op:pow", "op", i18n("x to the power of y")), d(7), d(8), d(9), mul,
                s ? k("2ˣ", "fn:pow2", "op", i18n("Two to the power of x")) : k("10ˣ", "fn:pow10", "op", i18n("Ten to the power of x")), d(4), d(5), d(6), sub,
                s ? k("logᵧx", "op:logy", "op", i18n("Logarithm of x to base y")) : k("log", "fn:log", "op", i18n("Common logarithm")), d(1), d(2), d(3), add,
                s ? k("eˣ", "fn:exp", "op", i18n("e to the power of x")) : k("ln", "fn:ln", "op", i18n("Natural logarithm")), neg, d(0), pt, eq];
        }
        return [
            k("%", "pct", "op", i18n("Percent")), k("CE", "ce", "op", i18n("Clear entry (Del)")), clr, back,
            k("¹/ₓ", "fn:inv", "op", i18n("Reciprocal")), k("x²", "fn:sqr", "op", i18n("Square")), k("²√x", "fn:sqrt", "op", i18n("Square root")), div,
            d(7), d(8), d(9), mul,
            d(4), d(5), d(6), sub,
            d(1), d(2), d(3), add,
            neg, d(0), pt, eq];
    }

    // ---- menus ------------------------------------------------------------------
    Native.NativeMenu {
        id: menu
        translucent: Style.blur
        onTriggered: id => page.act(id)
    }
    function trigEntries() {
        const names = ["sin", "cos", "tan", "sec", "csc", "cot"];
        const entries = (prefix, suffix, label) => names.map(n => ({ id: "fn:" + prefix + n + suffix, text: label(n) }));
        return entries("", "", n => n).concat([{ separator: true },
            { text: i18n("Inverse"), items: entries("a", "", n => n + "⁻¹") },
            { text: i18n("Hyperbolic"), items: entries("", "h", n => n + "h") },
            { text: i18n("Inverse hyperbolic"), items: entries("a", "h", n => n + "h⁻¹") }]);
    }
    function functionEntries() {
        return [
            { id: "fn:abs", text: i18n("Absolute value") + "  |x|" },
            { id: "fn:floor", text: i18n("Round down") + "  ⌊x⌋" },
            { id: "fn:ceil", text: i18n("Round up") + "  ⌈x⌉" },
            { separator: true },
            { id: "c:rand", text: i18n("Random number") }];
    }
    function bitwiseEntries() {
        return [
            { id: "op:and", text: "AND", shortcut: "&" }, { id: "op:or", text: "OR", shortcut: "|" },
            { id: "fn:not", text: "NOT", shortcut: "~" }, { id: "op:nand", text: "NAND" },
            { id: "op:nor", text: "NOR" }, { id: "op:xor", text: "XOR", shortcut: "^" }];
    }
    function shiftEntries() {
        return [
            { id: "shift:0", text: i18n("Arithmetic shift"), checkable: true, checked: Calc.shiftMode === 0 },
            { id: "shift:1", text: i18n("Logical shift"), checkable: true, checked: Calc.shiftMode === 1 },
            { id: "shift:2", text: i18n("Rotate"), checkable: true, checked: Calc.shiftMode === 2 }];
    }

    component BarButton: QQC2.ToolButton {
        focusPolicy: Qt.NoFocus
        font.pointSize: Kirigami.Theme.defaultFont.pointSize * 0.95
        Layout.preferredHeight: Kirigami.Units.gridUnit * 1.8
    }
    component MenuButton: BarButton {
        id: mb
        property var entries: () => []
        icon.name: "arrow-down"
        LayoutMirroring.enabled: true   // the arrow after the text
        LayoutMirroring.childrenInherit: true
        onClicked: menu.toggle(mb, 0, mb.height, entries())
    }

    // ---- layout -----------------------------------------------------------------
    ColumnLayout {
        anchors.fill: parent
        anchors.leftMargin: Kirigami.Units.smallSpacing * 1.5
        anchors.rightMargin: Kirigami.Units.smallSpacing * 1.5
        anchors.bottomMargin: Kirigami.Units.smallSpacing * 1.5
        spacing: Kirigami.Units.smallSpacing

        Display {
            id: display
            objectName: "display"
            Layout.fillWidth: true
            Layout.fillHeight: true
            Layout.minimumHeight: implicitHeight * 0.7
            Layout.maximumHeight: implicitHeight * 1.25
            largest: Kirigami.Units.gridUnit * (page.programmer ? 2.4 : 2.9)
        }

        // Programmer: the number in every base; a click types in that base
        ColumnLayout {
            visible: page.programmer
            spacing: 0
            Layout.fillWidth: true
            Repeater {
                model: [
                    { radix: 16, label: "HEX", text: Calc.hexText },
                    { radix: 10, label: "DEC", text: Calc.decText },
                    { radix: 8, label: "OCT", text: Calc.octText },
                    { radix: 2, label: "BIN", text: Calc.binText }]
                delegate: QQC2.AbstractButton {
                    id: base
                    required property var modelData
                    readonly property bool chosen: Calc.radix === modelData.radix
                    objectName: "radix" + modelData.label
                    focusPolicy: Qt.NoFocus
                    hoverEnabled: true
                    Layout.fillWidth: true
                    implicitHeight: Kirigami.Units.gridUnit * 1.55
                    Accessible.name: modelData.label + " " + modelData.text
                    onClicked: {
                        Calc.radix = modelData.radix;
                        Config.radix = modelData.radix;
                    }
                    background: Rectangle {
                        radius: Style.radiusSmall
                        color: base.hovered ? Style.navHover : "transparent"
                        Rectangle {
                            visible: base.chosen
                            width: Style.pillWidth
                            height: parent.height * 0.6
                            radius: width / 2
                            anchors.verticalCenter: parent.verticalCenter
                            color: Style.accent
                        }
                    }
                    contentItem: RowLayout {
                        spacing: Kirigami.Units.largeSpacing
                        QQC2.Label {
                            text: base.modelData.label
                            font.weight: base.chosen ? Font.Bold : Font.Normal
                            color: base.chosen ? Style.text : Style.subText
                            Layout.leftMargin: Kirigami.Units.largeSpacing
                            Layout.preferredWidth: Kirigami.Units.gridUnit * 2.2
                        }
                        QQC2.Label {
                            text: base.modelData.text
                            elide: Text.ElideLeft
                            font.features: { "tnum": 1 }
                            Layout.fillWidth: true
                        }
                    }
                }
            }
        }

        // Scientific: angle unit and F-E; the menus of further functions
        RowLayout {
            visible: page.scientific
            spacing: 2
            BarButton {
                objectName: "angleUnit"
                text: ["DEG", "RAD", "GRAD"][Calc.angleUnit]
                QQC2.ToolTip.text: [i18n("Degrees"), i18n("Radians"), i18n("Gradians")][Calc.angleUnit] + " (F3, F4, F5)"
                QQC2.ToolTip.visible: hovered
                QQC2.ToolTip.delay: Kirigami.Units.toolTipDelay
                onClicked: {
                    Calc.angleUnit = (Calc.angleUnit + 1) % 3;
                    Config.angleUnit = Calc.angleUnit;
                }
            }
            BarButton {
                objectName: "fe"
                text: "F-E"
                checkable: true
                checked: Calc.scientificNotation
                onToggled: Calc.scientificNotation = checked
                QQC2.ToolTip.text: i18n("Scientific notation (V)")
                QQC2.ToolTip.visible: hovered
                QQC2.ToolTip.delay: Kirigami.Units.toolTipDelay
            }
            Item { Layout.fillWidth: true }
            MenuButton {
                objectName: "trigMenu"
                text: i18n("Trigonometry")
                entries: page.trigEntries
            }
            MenuButton {
                objectName: "functionMenu"
                text: i18n("Function")
                entries: page.functionEntries
            }
        }
        // Programmer: word size and the bit operations
        RowLayout {
            visible: page.programmer
            spacing: 2
            BarButton {
                objectName: "wordSize"
                text: ({ 64: "QWORD", 32: "DWORD", 16: "WORD", 8: "BYTE" })[Calc.wordSize]
                QQC2.ToolTip.text: i18n("Word size: %1 bits", Calc.wordSize)
                QQC2.ToolTip.visible: hovered
                QQC2.ToolTip.delay: Kirigami.Units.toolTipDelay
                onClicked: {
                    Calc.wordSize = Calc.wordSize === 8 ? 64 : Calc.wordSize / 2;
                    Config.wordSize = Calc.wordSize;
                }
            }
            Item { Layout.fillWidth: true }
            MenuButton {
                objectName: "bitwiseMenu"
                text: i18n("Bitwise")
                entries: page.bitwiseEntries
            }
            MenuButton {
                objectName: "shiftMenu"
                text: i18n("Bit shift")
                entries: page.shiftEntries
            }
        }

        // memory
        RowLayout {
            objectName: "memoryKeys"
            spacing: 2
            Layout.fillWidth: true
            Layout.preferredHeight: Kirigami.Units.gridUnit * 1.8
            CalcButton { kind: "flat"; text: "MC"; tip: i18n("Clear all memory (Ctrl+L)"); enabled: Calc.memory.length > 0; onClicked: Calc.memoryClear(-1) }
            CalcButton { kind: "flat"; text: "MR"; tip: i18n("Memory recall (Ctrl+R)"); enabled: Calc.memory.length > 0 && !Calc.error; onClicked: Calc.memoryRecall(0) }
            CalcButton { kind: "flat"; text: "M+"; tip: i18n("Memory add (Ctrl+P)"); enabled: !Calc.error; onClicked: Calc.memoryAdd(0) }
            CalcButton { kind: "flat"; text: "M−"; tip: i18n("Memory subtract (Ctrl+Shift+M)"); enabled: !Calc.error; onClicked: Calc.memorySubtract(0) }
            CalcButton { kind: "flat"; text: "MS"; tip: i18n("Memory store (Ctrl+M)"); enabled: !Calc.error; onClicked: Calc.memoryStore() }
            CalcButton {
                kind: "flat"
                text: "M˅"
                tip: i18n("Memory")
                visible: !page.panelDocked
                enabled: Calc.memory.length > 0
                onClicked: page.memoryListRequested()
            }
        }

        GridLayout {
            id: keypad
            objectName: "keypad"
            Layout.fillWidth: true
            Layout.fillHeight: true
            Layout.preferredHeight: Kirigami.Units.gridUnit * (page.programmer ? 14 : page.scientific ? 17 : 16)
            columns: page.mode === 0 ? 4 : 5
            rowSpacing: 2
            columnSpacing: 2
            Repeater {
                id: keyRepeater
                model: page.keys
                delegate: CalcButton {
                    required property var modelData
                    objectName: "key:" + modelData.a
                    text: modelData.t
                    kind: modelData.kind
                    tip: modelData.tip
                    checked: modelData.a === "2nd" && page.second
                    enabled: page.keyEnabled(modelData.a)
                    onClicked: page.act(modelData.a)
                }
            }
        }
    }
}
