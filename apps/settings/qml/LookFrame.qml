/*
    Settings of the window frame below its pictures (KDE's window
    decoration module and the frame's own settings): border size, the
    title bar buttons (drag them between the left, the right and the
    spare buttons; or use a button's menu), double-click on the menu
    button, tooltips, and the options of Breeze, Klassy and Aurorae
    frames. Kept in kwinrc / breezerc / klassy/klassyrc / auroraerc;
    KWin reloads them right away.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Dialogs
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import ReBreeze.Settings
import ReBreeze.Ui
import ReBreeze.Ui.Native

ColumnLayout {
    id: root

    // the current frame: plugin ("org.kde.breeze") and theme
    property string plugin
    property string theme
    signal openLevel(string level)

    spacing: 4
    Layout.fillWidth: true

    function deco(key, fallback) { Sys.revision; return Sys.read("kwinrc", "org.kde.kdecoration2", key, fallback); }
    function setDeco(key, value) {
        Sys.write("kwinrc", "org.kde.kdecoration2", key, value);
        reload();
    }
    function reload() { Sys.emitSignal("/KWin", "org.kde.KWin", "reloadConfig"); }

    // ---- Buttons ------------------------------------------------------------
    // the letters KWin uses for the buttons
    readonly property var buttons: ({
        "M": [i18n("Window menu"), "application-menu"],
        "N": [i18n("Application menu"), "application-menu"],
        "S": [i18n("On all desktops"), "window-pin"],
        "H": [i18n("Context help"), "help-contextual"],
        "I": [i18n("Minimise"), "window-minimize"],
        "A": [i18n("Maximise"), "window-maximize"],
        "X": [i18n("Close"), "window-close"],
        "F": [i18n("Keep above other windows"), "window-keep-above"],
        "B": [i18n("Keep below other windows"), "window-keep-below"],
        "E": [i18n("Hide from screenshots and screen recordings"), "view-private"],
        "_": [i18n("Space"), "distribute-horizontal"]
    })
    readonly property var leftButtons: String(deco("ButtonsOnLeft", "MS")).split("").filter(c => buttons[c] !== undefined)
    readonly property var rightButtons: String(deco("ButtonsOnRight", "HIAX")).split("").filter(c => buttons[c] !== undefined)
    // buttons not in the title bar (the space can be used many times)
    readonly property var spareButtons: Object.keys(buttons).filter(c => c === "_" || (leftButtons.indexOf(c) < 0 && rightButtons.indexOf(c) < 0))
    function setButtons(l, r) {
        Sys.write("kwinrc", "org.kde.kdecoration2", "ButtonsOnLeft", l.join(""));
        Sys.write("kwinrc", "org.kde.kdecoration2", "ButtonsOnRight", r.join(""));
        reload();
    }
    // move a button: from "left"/"right"/"spare" at index to side at index
    function move(fromSide, fromIndex, toSide, toIndex) {
        const l = leftButtons.slice(), r = rightButtons.slice();
        let c;
        if (fromSide === "spare") c = spareButtons[fromIndex];
        else c = (fromSide === "left" ? l : r).splice(fromIndex, 1)[0];
        if (c === undefined) return;
        if (toSide === "left") l.splice(Math.min(toIndex, l.length), 0, c);
        else if (toSide === "right") r.splice(Math.min(toIndex, r.length), 0, c);
        setButtons(l, r);
    }

    // the button being dragged: follows the pointer above everything
    Rectangle {
        id: ghost
        property string letter: ""
        parent: QQC2.Overlay.overlay
        visible: letter !== ""
        z: 1000
        width: Kirigami.Units.gridUnit * 1.8; height: width
        radius: Style.radiusSmall
        color: Style.cardHover
        border.color: Style.accent
        Kirigami.Icon {
            anchors.centerIn: parent
            width: Kirigami.Units.iconSizes.small; height: width
            source: ghost.letter !== "" ? root.buttons[ghost.letter][1] : ""
        }
    }
    // a button in the title bar or among the spare ones
    component Chip: QQC2.AbstractButton {
        id: chip
        required property string modelData
        required property int index
        readonly property string letter: modelData
        property string side
        implicitWidth: Kirigami.Units.gridUnit * 1.8
        implicitHeight: implicitWidth
        hoverEnabled: true
        Accessible.name: root.buttons[letter][0]
        QQC2.ToolTip.text: root.buttons[letter][0]
        QQC2.ToolTip.visible: hovered && ghost.letter === ""
        QQC2.ToolTip.delay: Kirigami.Units.toolTipDelay
        background: Rectangle {
            radius: Style.radiusSmall
            color: chip.hovered ? Style.cardHover : "transparent"
            border.color: chip.visualFocus ? Style.accent : (chip.side === "spare" ? Style.cardBorder : "transparent")
        }
        contentItem: Kirigami.Icon {
            source: root.buttons[chip.letter][1]
            implicitWidth: Kirigami.Units.iconSizes.small
            implicitHeight: implicitWidth
            opacity: ghost.letter === chip.letter && chip.side !== "spare" ? 0.3 : 1
        }
        onClicked: {
            const spare = chip.side === "spare";
            const list = chip.side === "left" ? root.leftButtons : root.rightButtons;
            const entries = spare
                ? [{ id: "left", text: i18n("Add on the left") }, { id: "right", text: i18n("Add on the right") }]
                : [{ id: "moveLeft", text: i18n("Move left"), enabled: chip.index > 0 },
                   { id: "moveRight", text: i18n("Move right"), enabled: chip.index < list.length - 1 },
                   { id: "other", text: i18n("To the other side") },
                   { separator: true },
                   { id: "remove", text: i18n("Remove"), icon: "list-remove" }];
            menu.popup(chip, 0, chip.height, entries);
        }
        NativeMenu {
            id: menu
            onTriggered: id => {
                switch (id) {
                case "left": root.move("spare", chip.index, "left", root.leftButtons.length); break;
                case "right": root.move("spare", chip.index, "right", 0); break;
                case "moveLeft": root.move(chip.side, chip.index, chip.side, chip.index - 1); break;
                case "moveRight": root.move(chip.side, chip.index, chip.side, chip.index + 1); break;
                case "other": root.move(chip.side, chip.index, chip.side === "left" ? "right" : "left", chip.side === "left" ? 0 : root.leftButtons.length); break;
                case "remove": root.move(chip.side, chip.index, "spare", 0); break;
                }
            }
        }
        // dragging: the ghost follows, the drop place is found on release
        MouseArea {
            anchors.fill: parent
            acceptedButtons: Qt.LeftButton
            preventStealing: true
            property point start
            property bool dragging: false
            onPressed: mouse => { start = Qt.point(mouse.x, mouse.y); dragging = false; }
            onPositionChanged: mouse => {
                if (!dragging && Math.abs(mouse.x - start.x) + Math.abs(mouse.y - start.y) > 6) {
                    dragging = true;
                    ghost.letter = chip.letter;
                }
                if (dragging) {
                    const p = mapToItem(ghost.parent, mouse.x, mouse.y);
                    ghost.x = p.x - ghost.width / 2;
                    ghost.y = p.y - ghost.height / 2;
                }
            }
            onReleased: mouse => {
                if (!dragging) { chip.clicked(); return; }
                ghost.letter = "";
                dragging = false;
                root.dropAt(chip.side, chip.index, mapToItem(null, mouse.x, mouse.y));
            }
            onCanceled: { ghost.letter = ""; dragging = false; }
        }
    }
    // where a dragged button was let go: a side and the place in it
    function dropAt(fromSide, fromIndex, scenePoint) {
        for (const zone of [[leftZone, "left", root.leftButtons], [rightZone, "right", root.rightButtons], [spareZone, "spare", root.spareButtons]]) {
            const p = zone[0].mapFromItem(null, scenePoint.x, scenePoint.y);
            if (p.x < 0 || p.y < 0 || p.x > zone[0].width || p.y > zone[0].height) continue;
            if (zone[1] === "spare") { if (fromSide !== "spare") move(fromSide, fromIndex, "spare", 0); return; }
            const chipWidth = Kirigami.Units.gridUnit * 1.8 + 2;
            let index = Math.max(0, Math.round(p.x / chipWidth));
            if (zone[1] === "right") index = Math.max(0, zone[2].length - Math.round((zone[0].width - p.x) / chipWidth));
            if (fromSide === zone[1] && index > fromIndex) index--;
            move(fromSide, fromIndex, zone[1], index);
            return;
        }
    }

    SectionLabel { text: i18n("Title bar buttons") }
    Card {
        Layout.fillWidth: true
        ColumnLayout {
            spacing: Kirigami.Units.largeSpacing
            Layout.fillWidth: true
            QQC2.Label {
                text: i18n("Drag buttons between the title bar and the spare buttons, or click a button for its menu.")
                color: Style.subText
                wrapMode: Text.Wrap
                Layout.fillWidth: true
            }
            // a title bar: left buttons, the title, right buttons
            Rectangle {
                objectName: "titlebar"
                Layout.fillWidth: true
                implicitHeight: Kirigami.Units.gridUnit * 2.4
                radius: Style.radius
                color: Style.window
                border.color: Style.cardBorder
                Rectangle {
                    id: leftZone
                    anchors { left: parent.left; top: parent.top; bottom: parent.bottom; margins: 3 }
                    width: Math.max(Kirigami.Units.gridUnit * 3, leftRow.implicitWidth + Kirigami.Units.gridUnit * 2)
                    radius: Style.radiusSmall
                    color: ghost.letter !== "" ? Style.alpha(Style.accent, 0.12) : "transparent"
                    Row {
                        id: leftRow
                        anchors.left: parent.left
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 2
                        Repeater { model: root.leftButtons; delegate: Chip { side: "left" } }
                    }
                }
                QQC2.Label {
                    anchors.centerIn: parent
                    text: i18n("Title of the window")
                    font.weight: Font.DemiBold
                    color: Style.subText
                }
                Rectangle {
                    id: rightZone
                    anchors { right: parent.right; top: parent.top; bottom: parent.bottom; margins: 3 }
                    width: Math.max(Kirigami.Units.gridUnit * 3, rightRow.implicitWidth + Kirigami.Units.gridUnit * 2)
                    radius: Style.radiusSmall
                    color: ghost.letter !== "" ? Style.alpha(Style.accent, 0.12) : "transparent"
                    Row {
                        id: rightRow
                        anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 2
                        Repeater { model: root.rightButtons; delegate: Chip { side: "right" } }
                    }
                }
            }
            QQC2.Label { text: i18n("Spare buttons"); color: Style.subText }
            Rectangle {
                id: spareZone
                Layout.fillWidth: true
                implicitHeight: spareFlow.implicitHeight + 8
                radius: Style.radiusSmall
                color: ghost.letter !== "" ? Style.alpha(Style.negative, 0.08) : "transparent"
                border.color: Style.cardBorder
                Flow {
                    id: spareFlow
                    anchors.fill: parent
                    anchors.margins: 4
                    spacing: 4
                    Repeater { model: root.spareButtons; delegate: Chip { side: "spare" } }
                }
            }
            RowLayout {
                Layout.fillWidth: true
                Item { Layout.fillWidth: true }
                QQC2.Button {
                    text: i18n("Default buttons")
                    icon.name: "edit-reset"
                    onClicked: {
                        Sys.reset("kwinrc", "org.kde.kdecoration2", "ButtonsOnLeft");
                        Sys.reset("kwinrc", "org.kde.kdecoration2", "ButtonsOnRight");
                        root.reload();
                    }
                }
            }
        }
    }
    SwitchCard {
        iconName: "window-close"
        title: i18n("Close by double-clicking the menu button")
        subtitle: i18n("Hold the menu button to open the menu")
        isOn: root.deco("CloseOnDoubleClickOnMenu", false)
        onSwitched: on => root.setDeco("CloseOnDoubleClickOnMenu", on)
    }
    SwitchCard {
        iconName: "help-hint"
        title: i18n("Show tooltips of the buttons")
        isOn: root.deco("ShowToolTips", true)
        onSwitched: on => root.setDeco("ShowToolTips", on)
    }
    SwitchCard {
        iconName: "view-private"
        title: i18n("Always show the button to hide from screenshots")
        subtitle: root.leftButtons.indexOf("E") < 0 && root.rightButtons.indexOf("E") < 0 ? i18n("Add the button to the title bar first")
                                                                           : i18n("Otherwise only on windows that are hidden")
        enabled: root.leftButtons.indexOf("E") >= 0 || root.rightButtons.indexOf("E") >= 0
        isOn: root.deco("AlwaysShowExcludeFromCapture", false)
        onSwitched: on => root.setDeco("AlwaysShowExcludeFromCapture", on)
    }

    // ---- Border size -----------------------------------------------------
    SectionLabel { text: i18n("Frame") }
    ComboCard {
        objectName: "borderSize"
        iconName: "select-rectangular"
        title: i18n("Border size")
        subtitle: i18n("The edges around windows, for resizing them")
        model: [
            { value: "auto", text: i18n("As the theme suggests") },
            { value: "None", text: i18n("No borders") },
            { value: "NoSides", text: i18n("No side borders") },
            { value: "Tiny", text: i18n("Tiny") },
            { value: "Normal", text: i18n("Normal") },
            { value: "Large", text: i18n("Large") },
            { value: "VeryLarge", text: i18n("Very large") },
            { value: "Huge", text: i18n("Huge") },
            { value: "VeryHuge", text: i18n("Very huge") },
            { value: "Oversized", text: i18n("Oversized") }
        ]
        value: root.deco("BorderSizeAuto", true) ? "auto" : root.deco("BorderSize", "Normal")
        onActivated: v => {
            Sys.write("kwinrc", "org.kde.kdecoration2", "BorderSizeAuto", v === "auto");
            if (v !== "auto") Sys.write("kwinrc", "org.kde.kdecoration2", "BorderSize", v);
            root.reload();
        }
    }

    // ---- Breeze ------------------------------------------------------------
    ColumnLayout {
        visible: root.plugin === "org.kde.breeze"
        spacing: 4
        Layout.fillWidth: true
        function get(group, key, fallback) { Sys.revision; return Sys.read("breezerc", group, key, fallback); }
        // KDE's module keeps choices as their number, this page as their name
        function choice(group, key, names, fallback) {
            const v = String(get(group, key, fallback));
            return /^\d+$/.test(v) ? (names[Number(v)] || fallback) : v;
        }
        function set(group, key, value) {
            Sys.write("breezerc", group, key, value);
            Sys.emitSignal("/BreezeDecoration", "org.kde.Breeze.Style", "reparseConfiguration");
            root.reload();
        }
        id: breeze
        SectionLabel { text: i18n("Options of Breeze") }
        ComboCard {
            objectName: "breezeTitleAlignment"
            iconName: "format-justify-center"
            title: i18n("Title position")
            model: [
                { value: "AlignLeft", text: i18n("Left") },
                { value: "AlignCenter", text: i18n("Centre") },
                { value: "AlignCenterFullWidth", text: i18n("Centre of the whole width") },
                { value: "AlignRight", text: i18n("Right") }
            ]
            value: breeze.choice("Windeco", "TitleAlignment", ["AlignLeft", "AlignCenter", "AlignCenterFullWidth", "AlignRight"], "AlignCenterFullWidth")
            onActivated: v => breeze.set("Windeco", "TitleAlignment", v)
        }
        ComboCard {
            iconName: "zoom-in"
            title: i18n("Button size")
            model: [
                { value: "ButtonTiny", text: i18n("Tiny") },
                { value: "ButtonSmall", text: i18n("Small") },
                { value: "ButtonDefault", text: i18n("Medium") },
                { value: "ButtonLarge", text: i18n("Large") },
                { value: "ButtonVeryLarge", text: i18n("Very large") }
            ]
            value: breeze.choice("Windeco", "ButtonSize", ["ButtonTiny", "ButtonSmall", "ButtonDefault", "ButtonLarge", "ButtonVeryLarge"], "ButtonDefault")
            onActivated: v => breeze.set("Windeco", "ButtonSize", v)
        }
        Repeater {
            model: [
                ["Common", "OutlineEnabled", i18n("Outline around windows"), true],
                ["Common", "OutlineCloseButton", i18n("Circle around the close button"), false],
                ["Windeco", "DrawBorderOnMaximizedWindows", i18n("Borders on maximised and tiled windows"), false],
                ["Windeco", "DrawBackgroundGradient", i18n("Gradient in the title bar"), false],
                ["Common", "RoundedCorners", i18n("Round bottom corners of windows without borders"), true]
            ]
            delegate: SwitchCard {
                required property var modelData
                title: modelData[2]
                isOn: breeze.get(modelData[0], modelData[1], modelData[3])
                onSwitched: on => breeze.set(modelData[0], modelData[1], on)
            }
        }
        ExpanderCard {
            iconName: "edit-opacity"
            title: i18n("Shadow")
            subtitle: i18n("Size, strength and colour")
            ComboCard {
                title: i18n("Size")
                model: [
                    { value: "ShadowNone", text: i18n("None") },
                    { value: "ShadowSmall", text: i18n("Small") },
                    { value: "ShadowMedium", text: i18n("Medium") },
                    { value: "ShadowLarge", text: i18n("Large") },
                    { value: "ShadowVeryLarge", text: i18n("Very large") }
                ]
                value: breeze.choice("Common", "ShadowSize", ["ShadowNone", "ShadowSmall", "ShadowMedium", "ShadowLarge", "ShadowVeryLarge"], "ShadowLarge")
                onActivated: v => breeze.set("Common", "ShadowSize", v)
            }
            SliderCard {
                title: i18n("Strength")
                from: 25; to: 255
                value: breeze.get("Common", "ShadowStrength", 255)
                valueText: Math.round(value / 255 * 100) + " %"
                onChanged: v => breeze.set("Common", "ShadowStrength", Math.round(v))
            }
            ColorCard {
                title: i18n("Colour")
                color: { const c = String(breeze.get("Common", "ShadowColor", "0,0,0")).split(","); return Qt.rgba(c[0] / 255, c[1] / 255, c[2] / 255, 1); }
                onPicked: c => breeze.set("Common", "ShadowColor", Math.round(c.r * 255) + "," + Math.round(c.g * 255) + "," + Math.round(c.b * 255))
            }
        }
        SettingCard {
            objectName: "breezeExceptions"
            iconName: "window"
            title: i18n("Settings for certain windows")
            subtitle: i18n("Hide the title bar or change the border of single apps")
            onClicked: root.openLevel("exceptions")
        }
    }

    // ---- Klassy --------------------------------------------------------------
    ColumnLayout {
        visible: root.plugin === "org.kde.klassy"
        spacing: 4
        Layout.fillWidth: true
        id: klassy
        function get(group, key, fallback) { Sys.revision; return Sys.read("klassy/klassyrc", group, key, fallback); }
        function set(group, key, value) {
            Sys.write("klassy/klassyrc", group, key, value);
            Sys.emitSignal("/KlassyDecoration", "org.kde.Klassy.Style", "reparseConfiguration");
            root.reload();
        }
        SectionLabel { text: i18n("Options of Klassy") }
        ComboCard {
            objectName: "klassyIconStyle"
            iconName: "window-close"
            title: i18n("Button icons")
            comboWidth: Kirigami.Units.gridUnit * 13
            model: [
                { value: "StyleSystemIconTheme", text: i18n("From the icon theme") },
                { value: "StyleMaterialDynamic", text: "Material" },
                { value: "StyleOxygen", text: "Oxygen" },
                { value: "StyleKiteDynamic", text: "Kite" },
                { value: "StyleTraditionalDynamic", text: i18n("Traditional") },
                { value: "StyleMetro", text: "Metro" },
                { value: "StyleFluent", text: "Fluent" },
                { value: "StyleArk", text: "Ark" },
                { value: "StyleKisweetDynamic", text: "Kisweet" }
            ]
            value: klassy.get("Windeco", "ButtonIconStyle", "StyleMaterialDynamic")
            onActivated: v => klassy.set("Windeco", "ButtonIconStyle", v)
        }
        ComboCard {
            iconName: "shape-choose"
            title: i18n("Button shape")
            comboWidth: Kirigami.Units.gridUnit * 13
            model: [
                { value: "ShapeFullHeightRectangle", text: i18n("Full-height rectangle") },
                { value: "ShapeFullHeightRoundedRectangle", text: i18n("Full-height rounded rectangle") },
                { value: "ShapeIntegratedRoundedRectangle", text: i18n("Integrated rounded rectangle") },
                { value: "ShapeIntegratedRoundedRectangleGrouped", text: i18n("Integrated, grouped") },
                { value: "ShapeSmallCircle", text: i18n("Small circle") },
                { value: "ShapeSmallSquare", text: i18n("Small square") },
                { value: "ShapeSmallRoundedSquare", text: i18n("Small rounded square") }
            ]
            value: klassy.get("Windeco", "ButtonShape", "ShapeIntegratedRoundedRectangle")
            onActivated: v => klassy.set("Windeco", "ButtonShape", v)
        }
        ComboCard {
            iconName: "zoom-in"
            title: i18n("Icon size")
            model: ["IconTiny", "IconVerySmall", "IconSmall", "IconSmallMedium", "IconMedium", "IconLargeMedium", "IconLarge", "IconVeryLarge", "IconGiant", "IconHumongous"]
                .map((v, i) => ({ value: v, text: [i18n("Tiny"), i18n("Very small"), i18n("Small"), i18n("Small to medium"), i18n("Medium"), i18n("Medium to large"), i18n("Large"), i18n("Very large"), i18n("Giant"), i18n("Humongous")][i] }))
            value: klassy.get("Windeco", "IconSize", "IconLargeMedium")
            onActivated: v => klassy.set("Windeco", "IconSize", v)
        }
        ComboCard {
            iconName: "color-management"
            title: i18n("Button colours")
            comboWidth: Kirigami.Units.gridUnit * 13
            model: [
                { value: "TitleBarText", text: i18n("Title bar text") },
                { value: "TitleBarTextNegativeClose", text: i18n("Title bar text, red close") },
                { value: "Accent", text: i18n("Accent colour") },
                { value: "AccentNegativeClose", text: i18n("Accent colour, red close") },
                { value: "AccentTrafficLights", text: i18n("Traffic lights") }
            ]
            value: klassy.get("ButtonColors", "ButtonBackgroundColorsActive", "AccentNegativeClose")
            onActivated: v => { klassy.set("ButtonColors", "ButtonBackgroundColorsActive", v); klassy.set("ButtonColors", "ButtonBackgroundColorsInactive", v); }
        }
        SliderCard {
            iconName: "window"
            title: i18n("Window corner radius")
            from: 0; to: 24; stepSize: 0.5
            value: Number(klassy.get("Windeco", "WindowCornerRadius", "4"))
            valueText: Number(value).toFixed(1)
            onChanged: v => klassy.set("Windeco", "WindowCornerRadius", v)
        }
        ComboCard {
            iconName: "format-justify-center"
            title: i18n("Title position")
            model: [
                { value: "AlignLeft", text: i18n("Left") },
                { value: "AlignCenter", text: i18n("Centre") },
                { value: "AlignCenterFullWidth", text: i18n("Centre of the whole width") },
                { value: "AlignRight", text: i18n("Right") }
            ]
            value: klassy.get("TitleBarSpacing", "TitleAlignment", "AlignCenterFullWidth")
            onActivated: v => klassy.set("TitleBarSpacing", "TitleAlignment", v)
        }
        SliderCard {
            iconName: "edit-opacity"
            title: i18n("Title bar opacity")
            from: 0; to: 100
            value: klassy.get("TitleBarOpacity", "TitleBarOpacityActive", 100)
            valueText: Math.round(value) + " %"
            onChanged: v => klassy.set("TitleBarOpacity", "TitleBarOpacityActive", Math.round(v))
        }
        Repeater {
            model: [
                ["Windeco", "BoldTitle", i18n("Bold title"), true],
                ["Windeco", "DrawTitleBarSeparator", i18n("Line below the title bar"), true],
                ["Windeco", "MatchTitleBarToApplicationColor", i18n("Title bar in the colour of the app"), false],
                ["Windeco", "DrawBorderOnMaximizedWindows", i18n("Borders on maximised windows"), false],
                ["TitleBarOpacity", "BlurTransparentTitleBars", i18n("Blur behind see-through title bars"), true],
                ["Windeco", "AnimationsEnabled", i18n("Animations"), true]
            ]
            delegate: SwitchCard {
                required property var modelData
                title: modelData[2]
                isOn: klassy.get(modelData[0], modelData[1], modelData[3])
                onSwitched: on => klassy.set(modelData[0], modelData[1], on)
            }
        }
        ComboCard {
            iconName: "edit-opacity"
            title: i18n("Shadow size")
            model: [
                { value: "ShadowNone", text: i18n("None") },
                { value: "ShadowSmall", text: i18n("Small") },
                { value: "ShadowMedium", text: i18n("Medium") },
                { value: "ShadowLarge", text: i18n("Large") },
                { value: "ShadowVeryLarge", text: i18n("Very large") }
            ]
            value: klassy.get("ShadowStyle", "ShadowSizeActive", "ShadowLarge")
            onActivated: v => klassy.set("ShadowStyle", "ShadowSizeActive", v)
        }
        SettingCard {
            objectName: "klassyAll"
            iconName: "configure"
            title: i18n("All options of Klassy")
            subtitle: i18n("Every setting of the frame, with search")
            onClicked: root.openLevel("klassy")
        }
        SettingCard {
            objectName: "klassyPresets"
            iconName: "bookmarks"
            title: i18n("Presets of Klassy")
            subtitle: i18n("Use, save, import and export complete looks")
            onClicked: root.openLevel("klassypresets")
        }
        SettingCard {
            objectName: "klassyExceptions"
            iconName: "window"
            title: i18n("Settings for certain windows")
            subtitle: i18n("A preset, border or hidden title bar for single apps")
            onClicked: root.openLevel("klassyexceptions")
        }
    }

    // ---- Aurorae -----------------------------------------------------------
    // SVG themes: a button size in auroraerc, group = the theme's name
    // without "__aurorae__svg__", 0 (tiny) … 6 (oversized), 1 = normal
    // (Aurorae's own module and decoration read it so)
    ComboCard {
        objectName: "auroraeButtonSize"
        visible: root.plugin === "org.kde.kwin.aurorae" && root.theme.startsWith("__aurorae__svg__")
        readonly property string group: root.theme.replace(/^__aurorae__svg__/, "")
        iconName: "zoom-in"
        title: i18n("Button size")
        model: [
            { value: 0, text: i18n("Tiny") }, { value: 1, text: i18n("Normal") }, { value: 2, text: i18n("Large") },
            { value: 3, text: i18n("Very large") }, { value: 4, text: i18n("Huge") }, { value: 5, text: i18n("Very huge") },
            { value: 6, text: i18n("Oversized") }
        ]
        value: { Sys.revision; return Number(Sys.read("auroraerc", group, "ButtonSize", 1)); }
        onActivated: v => { Sys.write("auroraerc", group, "ButtonSize", v); root.reload(); }
    }
    // QML themes: their own options (contents/config/main.xml), kept in
    // auroraerc below a group named like the theme
    ColumnLayout {
        id: auroraeQml
        readonly property string xml: {
            if (root.plugin !== "org.kde.kwin.aurorae" || root.theme === "" || root.theme.startsWith("__aurorae__svg__")) return "";
            const rel = "/kwin/decorations/" + root.theme + "/contents/config/main.xml";
            for (const base of [Sys.homePath() + "/.local/share", "/usr/local/share", "/usr/share"])
                if (Sys.exists(base + rel)) return base + rel;
            return "";
        }
        visible: xml !== ""
        spacing: 4
        Layout.fillWidth: true
        SectionLabel { text: i18n("Options of the window frame") }
        LookKcfgOptions {
            objectName: "auroraeOptions"
            kcfg: auroraeQml.xml
            file: "auroraerc"
            baseGroup: root.theme
            onEdited: root.reload()
        }
    }
    SettingCard {
        Layout.topMargin: Kirigami.Units.largeSpacing
        iconName: "document-import"
        title: i18n("Install a window frame from a file")
        subtitle: i18n("An Aurorae theme archive")
        onClicked: installDialog.open()
    }
    Notice { id: message; visible: text !== ""; text: "" }
    FileDialog {
        id: installDialog
        title: i18n("Install a window frame")
        currentFolder: Nav.fileUrl(Sys.homePath())
        nameFilters: [i18n("Theme archives (*.tar.gz *.tgz *.tar.bz2 *.tar.xz)")]
        onAccepted: {
            // unpacked in a thread; LookThemes.archiveInstalled tells how it went
            message.type = "info";
            message.text = i18n("Installing the archive …");
            LookThemes.installArchiveAsync(String(selectedFile), "aurorae");
        }
        property var archiveDone: Connections {
            target: LookThemes
            function onArchiveInstalled(kind, err) {
                if (kind !== "aurorae") return;
                message.type = err === "" ? "positive" : "error";
                message.text = err === "" ? i18n("The window frame was installed.") : i18n("The window frame could not be installed: %1", err);
            }
        }
    }
}
