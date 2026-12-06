/*
    The background of a lock or login screen: the wallpaper plugin
    (picture, slide show, plain colour, picture of the day …) and the
    settings of that plugin, the keys of its main.xml. It only shows and
    reports values: the page decides where they are kept (kscreenlockerrc
    for the lock screen, the root-owned login config for the login screen).

    LookLockWallpaper {
        plugin: "org.kde.image"
        reader: (key, fallback) => …      // a key of the plugin's [General]
        onPluginChosen: id => …
        onEdited: (key, value) => …
    }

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

    property string plugin: "org.kde.image"
    // function (key, fallback) → the current value of a plugin setting
    property var reader: (key, fallback) => fallback
    // only plugins of the system (the login screen cannot read the home)
    property bool systemOnly: false
    signal pluginChosen(string id)
    signal edited(string key, var value)
    // new wallpapers or plugins were downloaded ("Get new …")
    signal refreshed()
    property int revision: 0

    spacing: 4
    Layout.fillWidth: true

    function get(key, fallback) { return root.reader(key, fallback); }
    function flag(key, fallback) { const v = get(key, fallback); return v === true || v === "true"; }

    // installed wallpaper plugins: [{value: id, text: name}]
    readonly property var plugins: {
        root.revision;
        const out = LookLogin.wallpaperPlugins(root.systemOnly);
        if (!out.some(p => p.value === root.plugin)) out.push({ value: root.plugin, text: root.plugin });
        return out;
    }
    readonly property var fillModes: [
        { value: 2, text: i18n("Fill") },
        { value: 1, text: i18n("Fit") },
        { value: 0, text: i18n("Stretch") },
        { value: 3, text: i18n("Tile") },
        { value: 4, text: i18n("Tile vertically") },
        { value: 5, text: i18n("Tile horizontally") },
        { value: 6, text: i18n("Centre") }
    ]
    readonly property bool isImage: plugin === "org.kde.image" || plugin === "org.kde.slideshow"
    readonly property bool hasFill: isImage || plugin === "org.kde.potd"
    // a picture that does not fill the screen leaves a border
    readonly property bool leavesBorder: [1, 6].indexOf(Number(get("FillMode", plugin === "org.kde.potd" ? 0 : 2))) >= 0
    // KConfig keeps colours as "r,g,b" or as a name
    function colorOf(v) {
        const m = String(v).match(/^(\d+),(\d+),(\d+)(?:,(\d+))?$/);
        return m ? Qt.rgba(m[1] / 255, m[2] / 255, m[3] / 255, m[4] === undefined ? 1 : m[4] / 255) : String(v);
    }
    function local(url) { return String(url).replace(/^file:\/\//, ""); }

    ComboCard {
        objectName: "wallpaperPlugin"
        iconName: "viewimage"
        title: i18n("Background type")
        model: root.plugins
        value: root.plugin
        comboWidth: Kirigami.Units.gridUnit * 13
        onActivated: v => root.pluginChosen(v)
    }

    // ---- Downloads (into the home: not for the login screen) -----------
    LookGetNew {
        visible: LookThemes.canGetNew() && !root.systemOnly && root.isImage
        knsrc: "wallpaper.knsrc"
        iconName: "get-hot-new-stuff"
        title: i18n("Get new wallpapers")
        onFinished: { root.revision++; root.refreshed(); }
    }
    LookGetNew {
        visible: LookThemes.canGetNew() && !root.systemOnly
        knsrc: "wallpaperplugin.knsrc"
        iconName: "get-hot-new-stuff"
        title: i18n("Get new kinds of background")
        subtitle: i18n("Wallpaper plugins from the KDE Store")
        onFinished: { root.revision++; root.refreshed(); }
    }

    // ---- One picture ---------------------------------------------------
    SettingCard {
        visible: root.plugin === "org.kde.image" || root.plugin === "org.kde.tiled"
        iconName: "edit-image"
        title: i18n("Picture")
        subtitle: {
            const img = root.local(root.get("Image", ""));
            return img === "" ? i18n("Default picture") : img.replace(/\/$/, "").split("/").pop();
        }
        chevron: false
        RowLayout {
            spacing: Kirigami.Units.smallSpacing
            QQC2.Button {
                text: i18n("Installed…")
                visible: root.plugin === "org.kde.image"
                onClicked: pictures.open()
            }
            QQC2.Button {
                text: i18n("Browse…")
                onClicked: picker.open()
            }
        }
    }
    FileDialog {
        id: picker
        title: i18n("Choose a picture")
        currentFolder: "file://" + Sys.homePath()
        nameFilters: [i18n("Pictures (*.jpg *.jpeg *.png *.webp *.avif *.svg)")]
        onAccepted: { root.edited("Image", "file://" + root.local(selectedFile)); root.edited("PreviewImage", "file://" + root.local(selectedFile)); }
    }
    // the installed wallpapers as small pictures
    FormDialog {
        id: pictures
        title: i18n("Installed pictures")
        contentWidth: Kirigami.Units.gridUnit * 34
        acceptText: i18n("Close")
        QQC2.ScrollView {
            Layout.fillWidth: true
            Layout.preferredHeight: Kirigami.Units.gridUnit * 22
            contentWidth: availableWidth
            GridLayout {
                width: parent.width
                columns: 4
                columnSpacing: Kirigami.Units.smallSpacing
                rowSpacing: Kirigami.Units.smallSpacing
                Repeater {
                    model: pictures.visible ? (root.revision, Sys.wallpapers()) : []
                    delegate: PreviewTile {
                        required property var modelData
                        Layout.fillWidth: true
                        implicitHeight: Kirigami.Units.gridUnit * 6
                        name: modelData.name
                        current: root.local(root.get("Image", "")).replace(/\/$/, "") === modelData.id
                        onClicked: {
                            root.edited("Image", "file://" + modelData.id);
                            root.edited("PreviewImage", "file://" + modelData.id);
                            pictures.close();
                        }
                        Image {
                            anchors.fill: parent
                            source: "file://" + modelData.preview
                            sourceSize.width: 240
                            fillMode: Image.PreserveAspectCrop
                            asynchronous: true
                        }
                    }
                }
            }
        }
    }

    // ---- Slide show ----------------------------------------------------
    ExpanderCard {
        visible: root.plugin === "org.kde.slideshow"
        iconName: "folder-pictures"
        title: i18n("Folders of the slide show")
        subtitle: {
            const n = root.slidePaths.length;
            return n === 0 ? i18n("The installed wallpapers") : i18np("%1 folder", "%1 folders", n);
        }
        Repeater {
            model: root.slidePaths
            delegate: SettingCard {
                required property string modelData
                iconName: "folder"
                title: modelData.replace(/\/$/, "").split("/").pop() || modelData
                subtitle: modelData
                chevron: false
                QQC2.ToolButton {
                    icon.name: "list-remove"
                    onClicked: root.edited("SlidePaths", root.slidePaths.filter(p => p !== modelData))
                    QQC2.ToolTip.text: i18n("Remove folder")
                    QQC2.ToolTip.visible: hovered
                    Accessible.name: QQC2.ToolTip.text
                }
            }
        }
        SettingCard {
            iconName: "list-add"
            title: i18n("Add a folder")
            onClicked: folderPicker.open()
        }
    }
    FolderDialog {
        id: folderPicker
        title: i18n("Add a folder")
        currentFolder: "file://" + Sys.homePath()
        onAccepted: root.edited("SlidePaths", root.slidePaths.concat([root.local(selectedFolder) + "/"]))
    }
    // ---- Pictures to leave out (UncheckedSlides) -----------------------
    readonly property var unchecked: {
        const v = root.get("UncheckedSlides", "");
        const list = Array.isArray(v) ? v : String(v).split(",");
        return list.map(s => String(s).trim()).filter(s => s !== "");
    }
    // read only while the list is open: folders can be big
    property bool slidesOpen: false
    readonly property var slides: slidesOpen && plugin === "org.kde.slideshow"
        ? LookLogin.slides(root.slidePaths.length > 0 ? root.slidePaths : ["preferred://wallpaperlocations"], 400) : []
    function setSlide(key, on) {
        const rest = root.unchecked.filter(k => k !== key);
        root.edited("UncheckedSlides", on ? rest : rest.concat([key]));
    }
    ExpanderCard {
        id: slidesCard
        objectName: "slidesCard"
        // the settings this list belongs to (for tests)
        readonly property Item settings: root
        visible: root.plugin === "org.kde.slideshow"
        iconName: "view-preview"
        title: i18n("Pictures of the slide show")
        subtitle: root.unchecked.length === 0 ? i18n("All pictures are shown; untick those to leave out")
                                              : i18np("%1 picture left out", "%1 pictures left out", root.unchecked.length)
        onExpandedChanged: if (expanded) root.slidesOpen = true
        QQC2.Label {
            visible: root.slidesOpen && root.slides.length === 0
            text: i18n("No pictures found in these folders.")
            color: Style.subText
            Layout.fillWidth: true
        }
        GridLayout {
            columns: Math.max(1, Math.floor(width / (Kirigami.Units.gridUnit * 8)))
            columnSpacing: Kirigami.Units.smallSpacing
            rowSpacing: Kirigami.Units.smallSpacing
            Layout.fillWidth: true
            Repeater {
                model: root.slides
                delegate: QQC2.AbstractButton {
                    id: slide
                    required property var modelData
                    readonly property bool shown: root.unchecked.indexOf(modelData.key) < 0
                    Layout.fillWidth: true
                    implicitHeight: Kirigami.Units.gridUnit * 5
                    hoverEnabled: true
                    checkable: true
                    checked: shown
                    onToggled: root.setSlide(modelData.key, checked)
                    Accessible.name: modelData.name
                    Accessible.role: Accessible.CheckBox
                    QQC2.ToolTip.text: modelData.name
                    QQC2.ToolTip.visible: hovered
                    QQC2.ToolTip.delay: Kirigami.Units.toolTipDelay
                    contentItem: Item {
                        Image {
                            anchors.fill: parent
                            source: slide.modelData.preview
                            sourceSize.width: Kirigami.Units.gridUnit * 10
                            fillMode: Image.PreserveAspectCrop
                            asynchronous: true
                            opacity: slide.shown ? 1 : 0.35
                        }
                        QQC2.CheckBox {
                            anchors.top: parent.top
                            anchors.right: parent.right
                            checked: slide.shown
                            onToggled: root.setSlide(slide.modelData.key, checked)
                            Accessible.name: slide.modelData.name
                        }
                    }
                    background: Rectangle {
                        radius: Style.radius
                        color: "transparent"
                        border.width: slide.visualFocus ? 2 : 1
                        border.color: slide.visualFocus ? Style.accent : Qt.rgba(0.5, 0.5, 0.5, 0.25)
                    }
                }
            }
        }
        SettingCard {
            visible: root.unchecked.length > 0
            iconName: "edit-undo"
            title: i18n("Show all pictures again")
            onClicked: root.edited("UncheckedSlides", [])
        }
    }
    readonly property var slidePaths: {
        const v = root.get("SlidePaths", "");
        const list = Array.isArray(v) ? v : String(v).split(",");
        return list.map(s => s.trim()).filter(s => s !== "" && !s.startsWith("preferred://"));
    }
    readonly property int interval: Number(get("SlideInterval", 900))
    SpinCard {
        visible: root.plugin === "org.kde.slideshow"
        iconName: "chronometer"
        title: i18n("Change the picture every")
        suffix: " " + i18n("min")
        from: 0; to: 1440
        value: Math.floor(root.interval / 60)
        onChanged: v => root.edited("SlideInterval", Math.max(1, v * 60 + root.interval % 60))
    }
    SpinCard {
        visible: root.plugin === "org.kde.slideshow"
        iconName: "chronometer"
        title: i18n("and seconds")
        suffix: " " + i18n("s")
        from: 0; to: 59
        value: root.interval % 60
        onChanged: v => root.edited("SlideInterval", Math.max(1, Math.floor(root.interval / 60) * 60 + v))
    }
    ComboCard {
        visible: root.plugin === "org.kde.slideshow"
        iconName: "view-sort"
        title: i18n("Order")
        model: [
            { value: 0, text: i18n("Random") },
            { value: 1, text: i18n("A to Z") },
            { value: 2, text: i18n("Z to A") },
            { value: 4, text: i18n("Newest first") },
            { value: 3, text: i18n("Oldest first") }
        ]
        value: Number(root.get("SlideshowMode", 0))
        onActivated: v => root.edited("SlideshowMode", v)
    }
    SwitchCard {
        visible: root.plugin === "org.kde.slideshow"
        iconName: "folder"
        title: i18n("Folder by folder")
        subtitle: i18n("Shows the pictures of one folder before the next")
        isOn: root.flag("SlideshowFoldersFirst", false)
        onSwitched: on => root.edited("SlideshowFoldersFirst", on)
    }

    // ---- Picture of the day -------------------------------------------
    ComboCard {
        visible: root.plugin === "org.kde.potd"
        iconName: "internet-services"
        title: i18n("Picture from")
        model: [
            { value: "apod", text: i18n("NASA Astronomy Picture of the Day") },
            { value: "bing", text: "Bing" },
            { value: "flickr", text: "Flickr" },
            { value: "simonstalenhag", text: "Simon Stålenhag" },
            { value: "wcpotd", text: i18n("Wikimedia Commons") }
        ]
        value: String(root.get("Provider", "apod"))
        comboWidth: Kirigami.Units.gridUnit * 14
        onActivated: v => root.edited("Provider", v)
    }
    SwitchCard {
        visible: root.plugin === "org.kde.potd"
        iconName: "network-mobile-100"
        title: i18n("Also on metered connections")
        subtitle: i18n("Download the new picture on mobile data too")
        isOn: Number(root.get("UpdateOverMeteredConnection", 0)) === 1
        onSwitched: on => root.edited("UpdateOverMeteredConnection", on ? 1 : 0)
    }

    // ---- Fit and border ------------------------------------------------
    ComboCard {
        visible: root.hasFill
        iconName: "zoom-fit-best"
        title: i18n("Fit")
        subtitle: i18n("How the picture fills the screen")
        model: root.fillModes
        value: Number(root.get("FillMode", root.plugin === "org.kde.potd" ? 0 : 2))
        onActivated: v => root.edited("FillMode", v)
    }
    SwitchCard {
        visible: root.isImage && root.leavesBorder
        iconName: "blurfx"
        title: i18n("Blurred picture around it")
        subtitle: i18n("Fills the border with a blurred copy instead of a colour")
        isOn: root.flag("Blur", false)
        onSwitched: on => root.edited("Blur", on)
    }
    ColorCard {
        visible: root.plugin === "org.kde.color" || (root.hasFill && root.leavesBorder && !root.flag("Blur", false))
        iconName: "color-fill"
        title: root.plugin === "org.kde.color" ? i18n("Colour") : i18n("Border colour")
        color: root.colorOf(root.get("Color", root.plugin === "org.kde.color" ? "#1d99f3" : (root.plugin === "org.kde.image" ? "#ffffff" : "#000000")))
        onPicked: c => root.edited("Color", c.toString())
    }
    QQC2.Label {
        visible: ["org.kde.image", "org.kde.slideshow", "org.kde.potd", "org.kde.color", "org.kde.tiled"].indexOf(root.plugin) < 0
        text: i18n("This background has no settings.")
        color: Style.subText
        Layout.leftMargin: Kirigami.Units.smallSpacing
    }
}
