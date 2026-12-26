/*
    Own page "Background": the desktop picture as a large preview, two rows
    of the installed wallpapers (all of them one level deeper, so the
    settings below stay in reach), then everything of KDE's wallpaper
    module: the kind of background (picture, slide show, plain colour,
    picture of the day …) with its settings (LookLockWallpaper), light
    and dark variants, one background for all screens or one per screen,
    and the same picture on the lock screen. Applied through Plasma
    (PlasmaShell.setWallpaper), like the KDE module does.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Dialogs
import QtQuick.Effects
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import ReBreeze.Settings
import ReBreeze.Ui

OwnPage {
    id: page
    area: "appearance"
    title: i18n("Background")

    // "" = the page, "all" = every picture
    property string level: ""
    trail: level === "all" ? [i18n("All pictures")] : []
    function goToLevel(index) { if (index === 0) level = ""; }
    onLevelChanged: contentItem.contentY = 0

    // goes up after "Get new wallpapers"
    property int downloads: 0
    readonly property var walls: { downloads; return Sys.wallpapers(); }
    // the folder or file of the current wallpaper (Desktop.wallpaper is
    // the image inside a folder)
    readonly property string current: page.imagePath !== "" ? page.imagePath : Desktop.wallpaper.replace(/^file:\/\//, "")
    function isCurrent(id) {
        return current === id || current.startsWith(id + "/");
    }
    // Plasma's screens and the one being set ("all" by default, like KDE)
    readonly property var screens: { LookThemes.revision; return LookThemes.wallpaperScreens(); }
    property bool allScreens: true
    property int screen: screens.length > 0 ? screens[0].id : 0
    // what the chosen screen uses, with the changes made here on top
    // (Plasma writes its config a moment later)
    readonly property var wall: { LookThemes.revision; Desktop.wallpaper; return LookThemes.wallpaperOf(page.screen); }
    property var pending: ({})
    property string pendingPlugin: ""
    onScreenChanged: { pending = {}; pendingPlugin = ""; }
    readonly property string plugin: pendingPlugin !== "" ? pendingPlugin : wall.plugin
    function value(key, fallback) {
        if (pending[key] !== undefined) return pending[key];
        const v = wall.plugin === plugin ? wall.General[key] : undefined;
        return v === undefined ? fallback : v;
    }
    readonly property int fillMode: Number(value("FillMode", 2))
    property string chosen: ""   // the last picture set here (for the lock screen)

    // sets keys of the plugin on the chosen screen(s)
    function setValues(plugin, values) {
        const p = Object.assign({}, plugin === page.plugin ? pending : {});
        for (const k in values) p[k] = values[k];
        pending = p;
        pendingPlugin = plugin;
        for (const s of (allScreens ? screens.map(s => s.id) : [screen])) LookThemes.setWallpaper(plugin, values, s);
        later.restart();
    }
    function apply(path, mode) {
        page.chosen = path;
        setValues("org.kde.image", { Image: Nav.fileUrl(path), PreviewImage: Nav.fileUrl(path), FillMode: mode });
    }
    // light/dark variants of a wallpaper package
    readonly property string imagePath: Nav.localPath(String(value("Image", "")).replace(/#.*$/, "")).replace(/\/$/, "")
    readonly property bool hasVariants: plugin === "org.kde.image" && imagePath !== "" && Sys.exists(imagePath + "/contents/images_dark")
    // the picture of the preview: the chosen screen's own picture file,
    // else the image Plasma shows (the largest of a wallpaper package)
    readonly property string previewSource: plugin === "org.kde.image" && /\.(jpe?g|png|webp|avif|svg)$/i.test(imagePath)
                                            ? Nav.fileUrl(imagePath) : Desktop.wallpaper
    function lockScreenUses(path) {
        Sys.revision;
        // only when the lock screen uses the picture plugin at all (it may
        // show a slideshow or a colour, whatever "Image" still holds)
        if (Sys.read("kscreenlockerrc", "Greeter", "WallpaperPlugin", "org.kde.image") !== "org.kde.image") return false;
        const img = String(Sys.read("kscreenlockerrc", "Greeter/Wallpaper/org.kde.image/General", "Image", ""));
        return img === path || img === Nav.fileUrl(path) || img === "file://" + path;
    }
    Timer { id: later; interval: 1500; onTriggered: { Desktop.refresh(); Sys.touch(); } }

    // ---- Preview -------------------------------------------------------
    Item {
        visible: page.level === ""
        Layout.fillWidth: true
        Layout.bottomMargin: Kirigami.Units.largeSpacing
        implicitHeight: Math.min(width * 9 / 16, Kirigami.Units.gridUnit * 18)
        Item {
            id: frame
            anchors.horizontalCenter: parent.horizontalCenter
            height: parent.height
            width: height * 16 / 9
            Image {
                id: big
                anchors.fill: parent
                source: page.previewSource
                sourceSize.width: 1280
                fillMode: [Image.Stretch, Image.PreserveAspectFit, Image.PreserveAspectCrop, Image.Tile,
                           Image.TileVertically, Image.TileHorizontally, Image.Pad][page.fillMode] ?? Image.PreserveAspectCrop
                asynchronous: true
                visible: false
            }
            Rectangle { id: mask; anchors.fill: parent; radius: Style.radius * 1.5; layer.enabled: true; visible: false }
            Rectangle {
                anchors.fill: parent
                radius: mask.radius
                color: "black"
                border.width: 1
                border.color: Style.cardBorder
            }
            MultiEffect {
                anchors.fill: parent
                source: big
                maskEnabled: true
                maskSource: mask
                visible: big.status === Image.Ready
            }
        }
    }

    // a grid of pictures; the tile size from the grid's width, not from
    // the tile's own: a height that follows the tile's width is not known
    // when the layout adds up its height (the last rows could not be
    // scrolled to)
    component WallGrid: GridLayout {
        Layout.fillWidth: true
        columns: Math.max(2, Math.floor(width / (Kirigami.Units.gridUnit * 9)))
        columnSpacing: Kirigami.Units.smallSpacing * 2
        rowSpacing: Kirigami.Units.smallSpacing * 2
        readonly property real tileWidth: (width - columnSpacing * (columns - 1)) / columns
    }
    component WallTile: QQC2.AbstractButton {
        id: tile
        required property var modelData
        readonly property bool current: page.isCurrent(modelData.id)
        Layout.fillWidth: true
        Layout.preferredWidth: 1
        // the height from the grid's tile width (see WallGrid)
        Layout.preferredHeight: Math.max(1, parent.tileWidth * 9 / 16)
        hoverEnabled: true
        activeFocusOnTab: true
        Accessible.name: modelData.name
        onClicked: page.apply(modelData.id, page.fillMode)
        QQC2.ToolTip.text: modelData.name
        QQC2.ToolTip.visible: hovered
        QQC2.ToolTip.delay: Kirigami.Units.toolTipDelay
        contentItem: Item {
            Image {
                id: thumb
                anchors.fill: parent
                source: Nav.fileUrl(tile.modelData.preview)
                sourceSize.width: 320
                fillMode: Image.PreserveAspectCrop
                asynchronous: true
                visible: false
            }
            Rectangle { id: thumbMask; anchors.fill: parent; radius: Style.radius; layer.enabled: true; visible: false }
            Rectangle { anchors.fill: parent; radius: Style.radius; color: Style.card }
            MultiEffect {
                anchors.fill: parent
                source: thumb
                maskEnabled: true
                maskSource: thumbMask
                opacity: tile.hovered || tile.current ? 1 : 0.9
            }
        }
        background: Rectangle {
            anchors.fill: parent
            anchors.margins: -3
            radius: Style.radius + 3
            color: "transparent"
            border.width: 2
            border.color: tile.current || tile.visualFocus ? Style.accent : "transparent"
        }
    }

    // ---- All pictures (one level deeper) -------------------------------
    WallGrid {
        id: wallGrid
        objectName: "wallGrid"
        visible: page.level === "all"
        Repeater {
            model: page.level === "all" ? page.walls : []
            delegate: WallTile {}
        }
    }

    // ---- Pictures: two rows, the current one first ---------------------
    SectionLabel { visible: page.level === ""; text: i18n("Pictures") }
    WallGrid {
        id: someGrid
        objectName: "someWalls"
        visible: page.level === ""
        Repeater {
            model: {
                const cur = page.walls.filter(w => page.isCurrent(w.id));
                return cur.concat(page.walls.filter(w => !page.isCurrent(w.id))).slice(0, someGrid.columns * 2);
            }
            delegate: WallTile {}
        }
    }
    SettingCard {
        objectName: "allWalls"
        visible: page.level === "" && page.walls.length > someGrid.columns * 2
        Layout.topMargin: Kirigami.Units.smallSpacing * 2
        iconName: "view-preview"
        title: i18n("All pictures")
        subtitle: i18np("%1 picture", "%1 pictures", page.walls.length)
        onClicked: page.level = "all"
    }
    // ---- The rest of the page (not on the level of all pictures) ------
    ColumnLayout {
        visible: page.level === ""
        spacing: 4
        Layout.fillWidth: true

        // ---- Screens -----------------------------------------------------
        SwitchCard {
            objectName: "allScreens"
            visible: page.screens.length > 1
            Layout.topMargin: Kirigami.Units.smallSpacing * 2
            iconName: "monitor"
            title: i18n("Same background on all screens")
            isOn: page.allScreens
            onSwitched: on => page.allScreens = on
        }
        ComboCard {
            objectName: "screenChoice"
            visible: page.screens.length > 1 && !page.allScreens
            iconName: "monitor"
            title: i18n("Screen")
            model: page.screens.map(s => ({ value: s.id, text: (Sys.monitorName(s.name) || s.name || i18n("Screen %1", s.id + 1)) }))
            value: page.screen
            onActivated: v => page.screen = v
        }

        // ---- Kind of background and its settings --------------------------
        SectionLabel { text: i18n("Background") }
        LookLockWallpaper {
            objectName: "wallpaperSettings"
            plugin: page.plugin
            reader: (key, fallback) => page.value(key, fallback)
            onRefreshed: page.downloads++
            onPluginChosen: id => page.setValues(id, {})
            onEdited: (key, value) => {
                const v = {};
                v[key] = value;
                page.setValues(page.plugin, v);
            }
        }
        ComboCard {
            objectName: "dynamicMode"
            visible: page.hasVariants
            iconName: "weather-clear-night"
            title: i18n("Light and dark version")
            subtitle: i18n("This picture comes in a light and a dark version")
            comboWidth: Kirigami.Units.gridUnit * 13
            model: [
                { value: 0, text: i18n("Like the Plasma style") },
                { value: 1, text: i18n("Day and night") },
                { value: 2, text: i18n("Always light") },
                { value: 3, text: i18n("Always dark") }
            ]
            value: Number(page.value("DynamicMode", 0))
            onActivated: v => {
                const url = Nav.fileUrl(page.imagePath) + ["", "#day-night", "#light", "#dark"][v];
                page.setValues("org.kde.image", { DynamicMode: v, Image: url, PreviewImage: url });
            }
        }

        // ---- Lock screen ---------------------------------------------------
        SwitchCard {
            iconName: "system-lock-screen"
            title: i18n("Show it on the lock screen too")
            subtitle: i18n("The picture behind the clock when the screen is locked")
            readonly property string wall: page.current.replace(/\/contents\/images.*$/, "")
            isOn: page.lockScreenUses(wall)
            onSwitched: on => {
                Sys.write("kscreenlockerrc", "Greeter", "WallpaperPlugin", "org.kde.image");
                if (on) Sys.write("kscreenlockerrc", "Greeter/Wallpaper/org.kde.image/General", "Image", Nav.fileUrl(wall));
                else Sys.reset("kscreenlockerrc", "Greeter/Wallpaper/org.kde.image/General", "Image");
            }
        }

    }
}
