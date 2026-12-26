/*
    Own page for the "appearance" category: preview of the desktop,
    accent colour, transparency and quick access to the theme modules.
    All other appearance modules follow below as cards.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Effects
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import ReBreeze.Settings
import ReBreeze.Ui
import ReBreeze.Ui.Native

CategoryPage {
    id: page

    areaId: "appearance"
    skip: ["@wallpaper", "@themes", "@fonts", "@sounds"]

    function moduleName(id, fallback) {
        return Catalog.module(id).name || fallback;
    }

    // ReBreeze's own windows follow Glass.rounded by themselves; the window
    // decoration (Klassy) and the Plasma theme have to be told
    function setRounded(on) {
        Glass.rounded = on;
        if (Sys.exists(Sys.configPath() + "/klassy/klassyrc")) {
            const now = Number(Sys.read("klassy/klassyrc", "Windeco", "WindowCornerRadius", 12));
            if (!on && now > 0) Sys.write("rebreezerc", "Windows", "KlassyRadius", now);
            Sys.write("klassy/klassyrc", "Windeco", "WindowCornerRadius",
                      on ? Number(Sys.read("rebreezerc", "Windows", "KlassyRadius", 12)) : 0);
            Sys.emitSignal("/KlassyDecoration", "org.kde.Klassy.Style", "reparseConfiguration");
            Sys.emitSignal("/KWin", "org.kde.KWin", "reloadConfig");
        }
        // only between ReBreeze's two themes; another theme stays as it is
        const theme = Sys.read("plasmarc", "Theme", "name", "default");
        const wanted = on ? "rebreeze" : "rebreeze-square";
        if ((theme === "rebreeze" || theme === "rebreeze-square") && theme !== wanted
                && Sys.hasData("plasma/desktoptheme/" + wanted + "/metadata.json"))
            Sys.start("plasma-apply-desktoptheme", [wanted]);
    }

    // ReBreeze Glass, the own blur effect for KWin (kwin/effects/rebreeze-glass,
    // installed by glass.sh): it blurs in place of KWin's blur, never next
    // to it. With "Transparency effects" off it is only remembered (Paused).
    readonly property bool glassInstalled: { Sys.revision; return Sys.hasData("rebreeze-glass/plugin"); }
    readonly property bool glassOn: {
        Sys.revision;
        return Sys.read("kwinrc", "Plugins", "rebreezeglassEnabled", false) === true
            || Sys.read("kwinrc", "Effect-rebreezeglass", "Paused", false) === true;
    }
    function glassOption(key, fallback) {
        Sys.revision;
        return Number(Sys.read("kwinrc", "Effect-rebreezeglass", key, fallback));
    }
    function kwinEffect(method, effect) {
        Sys.callAsync("session", "org.kde.KWin", "/Effects", "org.kde.kwin.Effects", method, [effect]);
    }
    function setGlass(on) {
        const transparency = Desktop.blur;
        if (on) {
            Sys.write("kwinrc", "Plugins", "blurEnabled", false);
            Sys.write("kwinrc", "Plugins", "rebreezeglassEnabled", transparency);
            if (transparency) Sys.reset("kwinrc", "Effect-rebreezeglass", "Paused");
            else Sys.write("kwinrc", "Effect-rebreezeglass", "Paused", true);
            // the effect unloads KWin's blur itself once it is loaded; if this
            // KWin does not know it yet (installed in this session), KWin's
            // blur stays until the next sign-in
            if (transparency) kwinEffect("loadEffect", "rebreezeglass");
        } else {
            Sys.write("kwinrc", "Plugins", "rebreezeglassEnabled", false);
            Sys.reset("kwinrc", "Effect-rebreezeglass", "Paused");
            Sys.write("kwinrc", "Plugins", "blurEnabled", transparency);
            kwinEffect("unloadEffect", "rebreezeglass");
            if (transparency) kwinEffect("loadEffect", "blur");
        }
        Desktop.refresh();
    }
    // one value for several keys (the tint: the dark and the light scheme)
    function setGlassOption(keys, value) {
        for (const key of keys) Sys.write("kwinrc", "Effect-rebreezeglass", key, Math.round(value));
        kwinEffect("reconfigureEffect", "rebreezeglass");
    }

    header: Component { ColumnLayout {
        spacing: 4

        // plasma-apply-colorscheme failed: say what it said
        property string schemeError: ""
        Connections {
            target: Desktop
            function onColorSchemeFailed(error) { schemeError = error; }
        }
        Notice {
            objectName: "schemeError"
            visible: schemeError !== ""
            Layout.fillWidth: true
            type: "warning"
            text: i18n("The colour scheme could not be applied: %1", schemeError)
        }

        // ---- Preview and accent ----------------------------------------
        RowLayout {
            spacing: Kirigami.Units.gridUnit * 1.5
            Layout.fillWidth: true
            Layout.bottomMargin: Kirigami.Units.gridUnit

            Item {
                id: preview
                implicitWidth: Kirigami.Units.gridUnit * 16
                implicitHeight: implicitWidth * 9 / 16

                Image {
                    id: wall
                    anchors.fill: parent
                    source: Desktop.wallpaper
                    sourceSize.width: 640
                    fillMode: Image.PreserveAspectCrop
                    asynchronous: true
                    visible: false
                }
                Rectangle {
                    id: mask
                    anchors.fill: parent
                    radius: Style.radius * 1.5
                    layer.enabled: true
                    visible: false
                }
                Rectangle {
                    anchors.fill: parent
                    radius: mask.radius
                    color: Style.card
                    visible: wall.status !== Image.Ready
                }
                MultiEffect {
                    anchors.fill: parent
                    source: wall
                    maskEnabled: true
                    maskSource: mask
                    visible: wall.status === Image.Ready
                }
                // mini panel like the real one
                Rectangle {
                    anchors.bottom: parent.bottom
                    anchors.bottomMargin: parent.height * 0.05
                    anchors.horizontalCenter: parent.horizontalCenter
                    width: parent.width * 0.42
                    height: parent.height * 0.09
                    radius: height * 0.3
                    color: Qt.rgba(0.07, 0.075, 0.085, 0.82)
                    Row {
                        anchors.centerIn: parent
                        spacing: parent.height * 0.3
                        Repeater {
                            model: 5
                            Rectangle {
                                required property int index
                                width: preview.height * 0.045
                                height: width
                                radius: width * 0.25
                                color: index === 0 ? Style.accent : Qt.rgba(1, 1, 1, 0.75)
                            }
                        }
                    }
                }
                Rectangle {
                    anchors.fill: parent
                    radius: mask.radius
                    color: "transparent"
                    border.color: Style.cardBorder
                }
                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    activeFocusOnTab: true
                    Accessible.role: Accessible.Button
                    Accessible.name: i18n("Change the background")
                    Keys.onReturnPressed: page.moduleClicked("@wallpaper")
                    Keys.onSpacePressed: page.moduleClicked("@wallpaper")
                    onClicked: page.moduleClicked("@wallpaper")
                }
            }

            ColumnLayout {
                spacing: Kirigami.Units.smallSpacing
                Layout.fillWidth: true
                Layout.alignment: Qt.AlignTop

                QQC2.Label {
                    text: i18n("Mode")
                    font.weight: Font.DemiBold
                }
                RowLayout {
                    spacing: Kirigami.Units.smallSpacing
                    Layout.bottomMargin: Kirigami.Units.largeSpacing
                    QQC2.ButtonGroup { id: modeGroup }
                    Repeater {
                        model: [{ text: i18nc("colour mode", "Dark"), icon: "weather-clear-night", light: false },
                                { text: i18nc("colour mode", "Light"), icon: "weather-clear", light: true }]
                        delegate: QQC2.Button {
                            required property var modelData
                            text: modelData.text
                            icon.name: modelData.icon
                            checkable: true
                            checked: Desktop.lightMode === modelData.light
                            QQC2.ButtonGroup.group: modeGroup
                            onClicked: Desktop.setLightMode(modelData.light)
                        }
                    }
                }
                QQC2.Label {
                    text: i18n("Accent colour")
                    font.weight: Font.DemiBold
                }
                QQC2.Label {
                    text: i18n("Colours the selection, links and highlights.")
                    color: Style.subText
                    wrapMode: Text.WordWrap
                    Layout.fillWidth: true
                }
                Flow {
                    spacing: Kirigami.Units.largeSpacing
                    Layout.fillWidth: true
                    Layout.topMargin: Kirigami.Units.smallSpacing
                    Repeater {
                        model: Desktop.accents
                        delegate: QQC2.AbstractButton {
                            id: swatch
                            required property var modelData
                            readonly property bool current: Desktop.colorScheme === modelData.id || Desktop.colorScheme === modelData.lightId
                            implicitWidth: Kirigami.Units.gridUnit * 2
                            implicitHeight: implicitWidth
                            hoverEnabled: true
                            activeFocusOnTab: true
                            Accessible.name: modelData.name
                            QQC2.ToolTip.visible: hovered
                            QQC2.ToolTip.text: modelData.name
                            QQC2.ToolTip.delay: Kirigami.Units.toolTipDelay
                            onClicked: Desktop.setColorScheme(Desktop.lightMode ? modelData.lightId : modelData.id)
                            background: Item {
                                Rectangle {
                                    anchors.centerIn: parent
                                    width: parent.width
                                    height: width
                                    radius: width / 2
                                    color: "transparent"
                                    border.width: 2
                                    border.color: swatch.current || swatch.visualFocus ? Style.text : "transparent"
                                }
                                Rectangle {
                                    anchors.centerIn: parent
                                    width: parent.width - 8
                                    height: width
                                    radius: width / 2
                                    color: Desktop.lightMode ? swatch.modelData.lightColor || swatch.modelData.color : swatch.modelData.color
                                    scale: swatch.hovered ? 1.08 : 1
                                    Behavior on scale { NumberAnimation { duration: Style.animDuration / 2 } }
                                }
                            }
                        }
                    }
                }
            }
        }

        // ---- Quick settings ----------------------------------------------
        SettingCard {
            iconName: "viewimage"
            title: i18n("Background")
            subtitle: i18n("Desktop picture, fit, lock screen")
            onClicked: page.moduleClicked("@wallpaper")
        }
        SettingCard {
            iconName: "games-config-theme"
            title: i18n("Themes")
            subtitle: i18n("Colours, icons, pointer")
            onClicked: page.moduleClicked("@themes")
        }
        SettingCard {
            iconName: "font"
            title: i18n("Fonts")
            subtitle: i18n("Font, text size, smoothing")
            onClicked: page.moduleClicked("@fonts")
        }
        SettingCard {
            iconName: "audio-volume-high"
            title: i18n("System sounds")
            subtitle: Desktop.soundTheme
            onClicked: page.moduleClicked("@sounds")
        }
        SettingCard {
            iconName: "blurfx"
            title: i18n("Transparency effects")
            subtitle: i18n("Panel, menus and title bars translucent with blur")
            chevron: false
            onClicked: Desktop.blur = !Desktop.blur
            QQC2.Switch {
                id: blurSwitch
                checked: Desktop.blur
                onToggled: Desktop.blur = checked
                Accessible.name: i18n("Transparency effects")
            }
        }

        SwitchCard {
            objectName: "glassEffect"
            iconName: "blurfx"
            title: i18n("ReBreeze Glass")
            subtitle: page.glassInstalled ? i18n("ReBreeze's own blur for panel, menus and windows: stays readable over bright windows and does not turn see-through in the overview")
                                          : i18n("Not installed: ./glass.sh install builds it for this version of KWin")
            enabled: page.glassInstalled || page.glassOn
            isOn: page.glassOn
            onSwitched: on => page.setGlass(on)
        }
        SliderCard {
            objectName: "glassStrength"
            visible: page.glassOn
            iconName: "blurfx"
            title: i18n("Glass: blur strength")
            from: 1
            to: 15
            stepSize: 1
            value: page.glassOption("BlurStrength", 12)
            valueText: String(Math.round(value))
            fromText: i18n("Weak")
            toText: i18n("Strong")
            onMoved: v => page.setGlassOption(["BlurStrength"], v)
        }
        SliderCard {
            objectName: "glassTint"
            visible: page.glassOn
            iconName: "color-management"
            title: i18n("Glass: tint")
            from: 0
            to: 100
            stepSize: 1
            value: page.glassOption(Desktop.lightMode ? "TintStrengthLight" : "TintStrengthDark", 55)
            valueText: i18n("%1 %", Math.round(value))
            fromText: i18n("Untinted")
            toText: i18n("Tinted")
            onMoved: v => page.setGlassOption(["TintStrengthDark", "TintStrengthLight"], v)
        }

        // the one switch for the glass look of all ReBreeze apps; they
        // follow at once (rebreezerc, read live by every app)
        SwitchCard {
            objectName: "appsGlass"
            iconName: "window"
            title: i18n("Blur in ReBreeze apps")
            subtitle: Glass.available ? i18n("Settings, Files, Store and Task manager show the desktop wallpaper blurred behind them (Mica), never the windows behind")
                                      : i18n("Needs the blur effect of the desktop (Transparency effects above)")
            isOn: Glass.enabled
            onSwitched: on => Glass.enabled = on
        }
        SliderCard {
            objectName: "appsBlurStrength"
            visible: Glass.enabled
            iconName: "blurfx"
            title: i18n("Blur strength")
            from: 0
            to: 100
            stepSize: 1
            value: Glass.blurStrength
            valueText: i18n("%1 %", Math.round(value))
            fromText: i18n("Weak")
            toText: i18n("Strong")
            onMoved: v => Glass.blurStrength = v
        }

        // one switch for the corners everywhere: ReBreeze windows with their
        // own frame, the window decoration (Klassy) and the Plasma theme
        SwitchCard {
            objectName: "roundedCorners"
            iconName: "window"
            title: i18n("Rounded corners")
            subtitle: i18n("Windows, panel, start menu and popups")
            isOn: Glass.rounded
            onSwitched: on => page.setRounded(on)
        }

        SwitchCard {
            objectName: "systemControls"
            iconName: "preferences-desktop-theme-applications"
            title: i18n("Controls from the application style")
            subtitle: i18n("Text fields, sliders and lists of the ReBreeze apps look like in other KDE apps. Applies when an app is opened again")
            isOn: Glass.systemControls
            onSwitched: on => Glass.systemControls = on
        }

        QQC2.Label {
            text: i18n("More appearance settings")
            font.weight: Font.DemiBold
            Layout.topMargin: Kirigami.Units.gridUnit
        }
    } }
}
