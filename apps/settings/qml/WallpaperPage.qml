/*
    Own page "Background": the desktop picture as a large preview, the
    installed wallpapers as a grid, an own picture from the disk, how it
    fits the screen, and the same picture on the lock screen. Applied with
    plasma-apply-wallpaperimage, like the KDE module does.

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

    readonly property var walls: Sys.wallpapers()
    // the folder or file of the current wallpaper (Desktop.wallpaper is
    // the image inside a folder)
    readonly property string current: Desktop.wallpaper.replace(/^file:\/\//, "")
    function isCurrent(id) {
        return current === id || current.startsWith(id + "/");
    }
    readonly property int fillMode: {
        Sys.revision;
        const file = "plasma-org.kde.plasma.desktop-appletsrc";
        for (const c of Sys.groups(file, "Containments")) {
            const v = Sys.read(file, "Containments/" + c + "/Wallpaper/org.kde.image/General", "FillMode", -1);
            if (v >= 0) return v;
        }
        return 2;
    }
    property string chosen: ""   // the last picture set here (for the lock screen)

    function apply(path, mode) {
        page.chosen = path;
        Sys.start("plasma-apply-wallpaperimage", ["--fill-mode", modeName(mode), path]);
        later.restart();
    }
    function modeName(mode) {
        return ["stretch", "preserveAspectFit", "preserveAspectCrop", "tile", "tileVertically", "tileHorizontally", "pad"][mode] || "preserveAspectCrop";
    }
    function lockScreenUses(path) {
        Sys.revision;
        const img = String(Sys.read("kscreenlockerrc", "Greeter/Wallpaper/org.kde.image/General", "Image", ""));
        return img === path || img === "file://" + path;
    }
    Timer { id: later; interval: 1500; onTriggered: { Desktop.refresh(); Sys.touch(); } }

    // ---- Preview -------------------------------------------------------
    Item {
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
                source: Desktop.wallpaper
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

    // ---- Pictures ------------------------------------------------------
    SectionLabel { text: i18n("Pictures") }
    GridLayout {
        Layout.fillWidth: true
        columns: Math.max(2, Math.floor(width / (Kirigami.Units.gridUnit * 9)))
        columnSpacing: Kirigami.Units.smallSpacing * 2
        rowSpacing: Kirigami.Units.smallSpacing * 2
        Repeater {
            model: page.walls
            delegate: QQC2.AbstractButton {
                id: tile
                required property var modelData
                readonly property bool current: page.isCurrent(modelData.id)
                Layout.fillWidth: true
                Layout.preferredWidth: 1
                implicitHeight: width * 9 / 16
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
                        source: "file://" + tile.modelData.preview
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
        }
    }
    SettingCard {
        Layout.topMargin: Kirigami.Units.smallSpacing * 2
        iconName: "document-open"
        title: i18n("Choose a picture")
        subtitle: i18n("Any picture on this PC")
        chevron: false
        QQC2.Button {
            text: i18n("Browse…")
            onClicked: picker.open()
        }
    }
    FileDialog {
        id: picker
        title: i18n("Choose a picture")
        currentFolder: "file://" + Sys.homePath()
        nameFilters: [i18n("Pictures (*.jpg *.jpeg *.png *.webp *.avif *.svg)")]
        onAccepted: page.apply(String(selectedFile).replace(/^file:\/\//, ""), page.fillMode)
    }

    // ---- Fit -----------------------------------------------------------
    ComboCard {
        iconName: "zoom-fit-best"
        title: i18n("Choose a fit")
        subtitle: i18n("How the picture fills the screen")
        model: [
            { value: 2, text: i18n("Fill") },
            { value: 1, text: i18n("Fit") },
            { value: 0, text: i18n("Stretch") },
            { value: 3, text: i18n("Tile") },
            { value: 6, text: i18n("Centre") }
        ]
        value: page.fillMode
        onActivated: v => page.apply(page.current.replace(/\/contents\/images.*$/, ""), v)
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
            if (on) Sys.write("kscreenlockerrc", "Greeter/Wallpaper/org.kde.image/General", "Image", "file://" + wall);
            else Sys.reset("kscreenlockerrc", "Greeter/Wallpaper/org.kde.image/General", "Image");
        }
    }

    SectionLabel { text: i18n("More") }
    SettingCard {
        iconName: "configure"
        title: i18n("All settings")
        subtitle: i18n("Slide show, colour, picture of the day and the complete KDE module")
        onClicked: page.moduleClicked("kcm_wallpaper")
    }
}
