/*
    Colours of the "Themes" page: the accent colour (from the scheme,
    from the wallpaper or an own one) and the colour schemes as small
    windows in their colours. With full on (its own level) also a filter,
    installing a scheme from a file, editing and removing schemes, like
    KDE's colours module. Applied with plasma-apply-colorscheme.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Dialogs
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import ReBreeze.Settings
import ReBreeze.Ui

ColumnLayout {
    id: root

    property bool full: false
    signal editScheme(string id)
    signal openLevel()

    spacing: 4
    Layout.fillWidth: true

    readonly property var schemes: {
        LookThemes.revision; Sys.revision;
        const list = LookThemes.schemes();
        return list.filter(s => s.id.startsWith("ReBreeze")).concat(list.filter(s => !s.id.startsWith("ReBreeze")));
    }
    readonly property string current: { Sys.revision; LookThemes.revision; return Sys.read("kdeglobals", "General", "ColorScheme", "BreezeLight"); }
    // KDE's own choice of accent colours
    readonly property var swatches: ["#e93a9a", "#e93d58", "#e9643a", "#e8cb2d", "#3dd425", "#00d3b8", "#3daee9", "#b875dc", "#926ee4", "#686b6f"]
    function rgb(v) {
        const m = String(v).match(/^(\d+),(\d+),(\d+)/);
        return m ? Qt.rgba(m[1] / 255, m[2] / 255, m[3] / 255, 1) : (String(v).startsWith("#") ? String(v) : "transparent");
    }
    readonly property bool fromWallpaper: { Sys.revision; LookThemes.revision; return Sys.read("kdeglobals", "General", "accentColorFromWallpaper", false) === true; }
    readonly property string accent: {
        Sys.revision; LookThemes.revision;
        const v = Sys.read("kdeglobals", "General", "AccentColor", "");
        return v === "" ? "" : String(rgb(v));
    }
    // 0 = the scheme's own, 1 = wallpaper, 2 = own colour
    readonly property int accentMode: fromWallpaper ? 1 : (accent === "" ? 0 : 2)
    // the "light" or "dark" tab: at first that of the scheme in use
    property string filter: {
        const s = schemes.find(s => s.id === current);
        return s && !s.dark ? "light" : "dark";
    }
    property string search: ""

    function apply(id) {
        LookThemes.applyScheme(id, root.fromWallpaper ? "" : root.accent);
        if (root.fromWallpaper) later.restart();
        Sys.touch();
    }
    function setAccent(color) {
        Sys.write("kdeglobals", "General", "accentColorFromWallpaper", false);
        // the key itself, like the KDE module: plasma-apply-colorscheme only
        // tints the scheme with it, apps and this page read AccentColor
        if (String(color) !== "") {
            const c = Qt.color(String(color));
            Sys.write("kdeglobals", "General", "AccentColor", [c.r, c.g, c.b].map(x => Math.round(x * 255)).join(","));
            Sys.write("kdeglobals", "General", "LastUsedCustomAccentColor", String(color));
        } else {
            Sys.reset("kdeglobals", "General", "AccentColor");
        }
        LookThemes.applyScheme(root.current, String(color));
    }
    function setAccentMode(mode) {
        if (mode === 0) setAccent("");
        else if (mode === 1) {
            Sys.write("kdeglobals", "General", "accentColorFromWallpaper", true);
            LookThemes.accentFromWallpaper();
        } else {
            const last = Sys.read("kdeglobals", "General", "LastUsedCustomAccentColor", "");
            setAccent(last !== "" ? String(rgb(last)) : swatches[6]);
        }
    }
    // the wallpaper colour arrives after Plasma picked it
    Timer { id: later; interval: 300; onTriggered: LookThemes.accentFromWallpaper() }

    // ---- Accent ------------------------------------------------------------
    ComboCard {
        objectName: "accentMode"
        iconName: "color-management"
        title: i18n("Accent colour")
        subtitle: i18n("Colours the selection, links and highlights")
        model: [
            { value: 0, text: i18n("From the colour scheme") },
            { value: 1, text: i18n("From the wallpaper") },
            { value: 2, text: i18n("Own colour") }
        ]
        value: root.accentMode
        comboWidth: Kirigami.Units.gridUnit * 12
        onActivated: v => root.setAccentMode(v)
    }
    Flow {
        visible: root.accentMode === 2
        spacing: Kirigami.Units.largeSpacing
        Layout.fillWidth: true
        Layout.leftMargin: Kirigami.Units.gridUnit
        Layout.topMargin: Kirigami.Units.smallSpacing
        Layout.bottomMargin: Kirigami.Units.smallSpacing
        Repeater {
            model: root.swatches.concat(root.accent === "" || root.swatches.some(s => Qt.colorEqual(s, root.accent)) ? [] : [root.accent])
            delegate: QQC2.AbstractButton {
                id: swatch
                required property string modelData
                readonly property bool current: root.accent !== "" && Qt.colorEqual(modelData, root.accent)
                implicitWidth: Kirigami.Units.gridUnit * 1.8
                implicitHeight: implicitWidth
                hoverEnabled: true
                Accessible.name: modelData
                onClicked: root.setAccent(modelData)
                background: Rectangle {
                    radius: width / 2
                    color: swatch.modelData
                    border.width: swatch.current || swatch.visualFocus ? 3 : 1
                    border.color: swatch.current || swatch.visualFocus ? Style.text : Qt.rgba(0, 0, 0, 0.15)
                    scale: swatch.hovered ? 1.08 : 1
                }
            }
        }
        QQC2.RoundButton {
            icon.name: "color-picker"
            width: Kirigami.Units.gridUnit * 1.8
            height: width
            onClicked: accentDialog.open()
            QQC2.ToolTip.text: i18n("Other colour…")
            QQC2.ToolTip.visible: hovered
            Accessible.name: QQC2.ToolTip.text
        }
    }
    ColorDialog {
        id: accentDialog
        title: i18n("Accent colour")
        selectedColor: root.accent !== "" ? root.accent : root.swatches[6]
        onAccepted: root.setAccent(String(selectedColor))
    }

    // ---- Filter (full only) -------------------------------------------
    RowLayout {
        visible: root.full
        spacing: Kirigami.Units.smallSpacing
        Layout.fillWidth: true
        Layout.topMargin: Kirigami.Units.largeSpacing
        Kirigami.SearchField {
            Layout.fillWidth: true
            onTextChanged: root.search = text
        }
    }

    PillTabs {
        objectName: "schemeTabs"
        Layout.topMargin: Kirigami.Units.largeSpacing
        model: [{ value: "light", text: i18n("Light") }, { value: "dark", text: i18n("Dark") }]
        value: root.filter
        onPicked: v => root.filter = v
    }

    // ---- Schemes ------------------------------------------------------------
    GridLayout {
        objectName: "schemeGrid"
        columns: Math.max(1, Math.floor(width / (Kirigami.Units.gridUnit * 11)))
        columnSpacing: Kirigami.Units.largeSpacing
        rowSpacing: Kirigami.Units.largeSpacing
        Layout.fillWidth: true
        Layout.topMargin: Kirigami.Units.smallSpacing
        Repeater {
            model: root.schemes.filter(s => s.dark === (root.filter === "dark")
                                       && (root.search === "" || s.name.toLowerCase().indexOf(root.search.toLowerCase()) >= 0))
            delegate: PreviewTile {
                id: tile
                required property var modelData
                readonly property color hi: root.accent !== "" ? root.accent : (modelData.highlight || modelData.focus || "#48f")
                name: modelData.name
                current: modelData.id === root.current
                onClicked: root.apply(modelData.id)
                // a tiny window in the scheme's colours
                Rectangle {
                    anchors.fill: parent
                    radius: Style.radius - 2
                    color: tile.modelData.window || "#333"
                    border.color: Qt.rgba(0.5, 0.5, 0.5, 0.25)
                    clip: true
                    Rectangle {
                        width: parent.width; height: 12
                        radius: parent.radius
                        color: tile.modelData.accentTitle && root.accent !== "" ? tile.hi : (tile.modelData.header || tile.modelData.window)
                        Rectangle { anchors.centerIn: parent; width: parent.width * 0.3; height: 3; radius: 1.5; color: tile.modelData.windowText || "#ccc"; opacity: 0.7 }
                    }
                    Rectangle {
                        x: parent.width * 0.3; y: 18
                        width: parent.width * 0.7 - 6; height: parent.height - 24
                        radius: 3
                        color: tile.modelData.view || "#222"
                        Rectangle { x: 4; y: 5; width: parent.width - 8; height: 7; radius: 2; color: tile.hi }
                        Rectangle { x: 6; y: 17; width: parent.width * 0.75; height: 3; radius: 1.5; color: tile.modelData.text || "#ccc"; opacity: 0.6 }
                        Rectangle { x: 6; y: 24; width: parent.width * 0.5; height: 3; radius: 1.5; color: tile.modelData.link || tile.hi; opacity: 0.9 }
                    }
                    Rectangle { x: 6; y: 20; width: parent.width * 0.3 - 12; height: 3; radius: 1.5; color: tile.modelData.windowText || "#ccc"; opacity: 0.6 }
                    Rectangle { x: 6; y: 28; width: parent.width * 0.3 - 12; height: 8; radius: 2; color: tile.modelData.button || "#555" }
                }
                // edit and remove, on hover (full only)
                Row {
                    visible: root.full && (tile.hovered || tile.visualFocus || editButton.hovered || removeButton.hovered)
                    anchors.top: parent.top
                    anchors.right: parent.right
                    anchors.margins: 2
                    spacing: 2
                    QQC2.RoundButton {
                        id: editButton
                        icon.name: "document-edit"
                        width: Kirigami.Units.gridUnit * 1.5; height: width
                        onClicked: root.editScheme(tile.modelData.id)
                        QQC2.ToolTip.text: i18n("Edit colours")
                        QQC2.ToolTip.visible: hovered
                        Accessible.name: QQC2.ToolTip.text
                    }
                    QQC2.RoundButton {
                        id: removeButton
                        visible: tile.modelData.removable && !tile.current
                        icon.name: "edit-delete"
                        width: Kirigami.Units.gridUnit * 1.5; height: width
                        onClicked: { removeDialog.scheme = tile.modelData; removeDialog.open(); }
                        QQC2.ToolTip.text: i18n("Remove")
                        QQC2.ToolTip.visible: hovered
                        Accessible.name: QQC2.ToolTip.text
                    }
                }
            }
        }
    }

    // ---- Install and more (full) / entry to the level (compact) ----------
    SettingCard {
        visible: !root.full
        objectName: "colorsEntry"
        Layout.topMargin: Kirigami.Units.smallSpacing * 2
        iconName: "color-picker"
        title: i18n("Colour schemes")
        subtitle: i18n("Edit colours, tint, coloured title bars, install and remove schemes")
        onClicked: root.openLevel()
    }
    SettingCard {
        visible: root.full
        Layout.topMargin: Kirigami.Units.smallSpacing * 2
        iconName: "document-edit"
        title: i18n("Edit the current scheme")
        subtitle: i18n("Single colours, tint with the accent colour, coloured title bars, contrast")
        onClicked: root.editScheme(root.current)
    }
    SettingCard {
        visible: root.full
        iconName: "document-import"
        title: i18n("Install from a file")
        subtitle: i18n("A colour scheme file (.colors)")
        onClicked: installDialog.open()
    }
    Notice {
        id: message
        visible: text !== ""
        text: ""
    }
    FileDialog {
        id: installDialog
        title: i18n("Install a colour scheme")
        currentFolder: Nav.fileUrl(Sys.homePath())
        nameFilters: [i18n("Colour schemes (*.colors)")]
        onAccepted: {
            const id = LookThemes.installScheme(String(selectedFile));
            message.type = id !== "" ? "positive" : "error";
            message.text = id !== "" ? i18n("The colour scheme was installed.") : i18n("This file is not a colour scheme.");
        }
    }
    FormDialog {
        id: removeDialog
        property var scheme: null
        title: i18n("Remove colour scheme")
        acceptText: i18n("Remove")
        acceptIcon: "edit-delete"
        destructive: true
        onAccepted: LookThemes.removeScheme(scheme.id)
        QQC2.Label {
            textFormat: Text.PlainText
            text: removeDialog.scheme ? i18n("“%1” is moved to the trash.", removeDialog.scheme.name) : ""
            wrapMode: Text.Wrap
            Layout.fillWidth: true
        }
    }
}
