/*
    One button of a mouse or drawing tablet and what it does instead of its
    normal function: nothing changed, keys, a mouse click, a pen button or
    nothing at all. KWin's button rebinding reads this from kcminputrc
    [ButtonRebinds][<kind>][<device>] (or [ButtonRebinds][Mouse] for
    mice); the entry is a list: "Key,Meta+E", "MouseButton,<Qt button>,
    <modifiers>", "TabletToolButton,<code>" or "Disabled". For rings and
    dials of a tablet (relative: true) it is "AxisKey,<clockwise keys>,
    <counterclockwise keys>,<step>" (step: turning in 1/120 degree before
    the next key press), "Scroll" or "Disabled". The KDE mouse and tablet
    modules write the same.

    InputBindingCard { title: …; group: "ButtonRebinds/Mouse"; key: "ExtraButton1" }

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import org.kde.kquickcontrols as KQuickControls
import ReBreeze.Settings
import ReBreeze.Ui

SettingCard {
    id: card

    property string group
    property string key
    // offer "pen button" (only for buttons of a tablet)
    property bool penButtons: false
    // offer "do nothing"
    property bool canDisable: true
    // a ring or dial: keys for both directions or scrolling
    property bool relative: false

    chevron: false

    // the stored entry: [type, …]
    readonly property var entry: {
        Sys.revision;
        const raw = Sys.read("kcminputrc", group, key, "");
        if (Array.isArray(raw)) return raw.map(String);
        const s = String(raw || "");
        if (s === "") return [];
        return s.split(",");
    }
    readonly property string type: entry.length > 0 ? entry[0] : ""
    function save(list) {
        if (list.length === 0) Sys.reset("kcminputrc", group, key);
        else Sys.write("kcminputrc", group, key, list);
    }
    // keys of a ring or dial: [clockwise, counterclockwise, step]
    function saveAxis(up, down, step) {
        save(["AxisKey", up, down, String(step)]);
    }
    readonly property int axisStep: Number(entry[3] || 1200)

    readonly property var mouseButtons: [
        { value: 1, text: i18n("Left click") },
        { value: 4, text: i18n("Middle click") },
        { value: 2, text: i18n("Right click") },
        { value: 8, text: i18n("Back") },
        { value: 16, text: i18n("Forward") }
    ]
    // linux codes of the pen buttons
    readonly property var pens: [
        { value: 331, text: i18n("Pen button 1") },
        { value: 332, text: i18n("Pen button 2") },
        { value: 329, text: i18n("Pen button 3") }
    ]

    RowLayout {
        spacing: Kirigami.Units.smallSpacing
        QQC2.ComboBox {
            id: kind
            wheelEnabled: false
            Layout.preferredWidth: Kirigami.Units.gridUnit * 9
            textRole: "text"
            valueRole: "value"
            model: (card.relative ? [
                { value: "", text: i18n("The app decides") },
                { value: "AxisKey", text: i18n("Keys") },
                { value: "Scroll", text: i18n("Scroll") }
            ] : [
                { value: "", text: i18n("Normal") },
                { value: "Key", text: i18n("Keys") },
                { value: "MouseButton", text: i18n("Mouse click") }
            ]).concat(card.penButtons ? [{ value: "TabletToolButton", text: i18n("Pen button") }] : [])
             .concat(card.canDisable ? [{ value: "Disabled", text: i18n("Nothing") }] : [])
            currentIndex: Math.max(0, indexOfValue(card.type))
            onActivated: {
                if (currentValue === "") card.save([]);
                else if (currentValue === "Key") keys.startCapturing();
                else if (currentValue === "AxisKey") card.saveAxis("", "", card.axisStep);
                else if (currentValue === "Scroll") card.save(["Scroll"]);
                else if (currentValue === "MouseButton") card.save(["MouseButton", "1", "0"]);
                else if (currentValue === "TabletToolButton") card.save(["TabletToolButton", "331"]);
                else card.save(["Disabled"]);
            }
            Accessible.name: card.title
        }
        KQuickControls.KeySequenceItem {
            id: keys
            visible: card.type === "Key" || kind.currentValue === "Key"
            keySequence: card.type === "Key" ? card.entry.slice(1).join(",") : ""
            showCancelButton: false
            modifierlessAllowed: true
            checkForConflictsAgainst: KQuickControls.ShortcutType.None
            onKeySequenceModified: {
                const k = Sys.keyPortable(keySequence);
                card.save(k === "" ? [] : ["Key", k]);
            }
            onCaptureFinished: kind.currentIndex = Qt.binding(() => Math.max(0, kind.indexOfValue(card.type)))
        }
        // a ring or dial: keys for each direction and how often
        QQC2.Label {
            visible: card.type === "AxisKey"
            text: i18n("Clockwise")
            color: Style.subText
        }
        KQuickControls.KeySequenceItem {
            id: upKeys
            visible: card.type === "AxisKey"
            keySequence: card.type === "AxisKey" ? (card.entry[1] || "") : ""
            showCancelButton: false
            modifierlessAllowed: true
            checkForConflictsAgainst: KQuickControls.ShortcutType.None
            onKeySequenceModified: card.saveAxis(Sys.keyPortable(keySequence), card.entry[2] || "", card.axisStep)
        }
        QQC2.Label {
            visible: card.type === "AxisKey"
            text: i18n("Counterclockwise")
            color: Style.subText
        }
        KQuickControls.KeySequenceItem {
            id: downKeys
            visible: card.type === "AxisKey"
            keySequence: card.type === "AxisKey" ? (card.entry[2] || "") : ""
            showCancelButton: false
            modifierlessAllowed: true
            checkForConflictsAgainst: KQuickControls.ShortcutType.None
            onKeySequenceModified: card.saveAxis(card.entry[1] || "", Sys.keyPortable(keySequence), card.axisStep)
        }
        QQC2.ComboBox {
            visible: card.type === "AxisKey"
            wheelEnabled: false
            textRole: "text"
            valueRole: "value"
            // a key press every n degrees of turning
            model: [240, 600, 1200, 2700, 5400].concat([240, 600, 1200, 2700, 5400].indexOf(card.axisStep) < 0 ? [card.axisStep] : [])
                .map(v => ({ value: v, text: i18n("A key every %1°", Math.round(v / 12) / 10) }))
            currentIndex: Math.max(0, indexOfValue(card.axisStep))
            onActivated: card.saveAxis(card.entry[1] || "", card.entry[2] || "", currentValue)
            Accessible.name: i18n("How often a key is sent while turning")
        }
        QQC2.ComboBox {
            visible: card.type === "MouseButton"
            wheelEnabled: false
            textRole: "text"
            valueRole: "value"
            model: card.mouseButtons
            currentIndex: Math.max(0, indexOfValue(Number(card.entry[1] || 1)))
            onActivated: card.save(["MouseButton", String(currentValue), card.entry[2] || "0"])
            Accessible.name: i18n("Mouse button")
        }
        // modifier keys held during the click
        Repeater {
            model: card.type === "MouseButton" ? [
                { flag: 0x04000000, text: i18n("Ctrl") },
                { flag: 0x02000000, text: i18n("Shift") },
                { flag: 0x08000000, text: i18n("Alt") },
                { flag: 0x10000000, text: i18n("Meta") }
            ] : []
            delegate: QQC2.CheckBox {
                required property var modelData
                text: modelData.text
                checked: (Number(card.entry[2] || 0) & modelData.flag) !== 0
                onToggled: card.save(["MouseButton", card.entry[1] || "1", String(checked ? (Number(card.entry[2] || 0) | modelData.flag) : (Number(card.entry[2] || 0) & ~modelData.flag))])
            }
        }
        QQC2.ComboBox {
            visible: card.type === "TabletToolButton"
            wheelEnabled: false
            textRole: "text"
            valueRole: "value"
            model: card.pens
            currentIndex: Math.max(0, indexOfValue(Number(card.entry[1] || 331)))
            onActivated: card.save(["TabletToolButton", String(currentValue)])
            Accessible.name: i18n("Pen button")
        }
    }
}
