/*
    Setting cards: the rows every settings page is made of. All of them
    work: the values live in this page.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import ReBreeze.Ui

ScrollPage {
    id: page

    property bool wifi: true
    property string theme: "auto"
    property real volume: 60
    property int delay: 500
    property string name: i18n("Test computer")
    property color highlight: "#3daee9"
    property string folder: "/home/test/Downloads"
    property string focusMode: "click"
    property bool nightLight: false
    property real warmth: 4500
    property string nightFrom: "sunset"

    PageTitle {
        title: i18n("Setting cards")
        subtitle: i18n("One row per setting: icon, title, a short line and the control on the right")
    }

    Sample {
        title: "SettingCard"
        description: i18n("The base of all cards. With a chevron it leads to another page; with something inside, that is its control on the right.")
        code: `
            SettingCard {
                iconName: "preferences-desktop-display"
                title: i18n("Display"); subtitle: i18n("Brightness, resolution")
                onClicked: openPage("display")
            }
            SettingCard { title: i18n("Version"); chevron: false; Label { text: "6.4" } }`
        SettingCard {
            iconName: "preferences-desktop-display"
            title: i18n("Display")
            subtitle: i18n("Brightness, resolution, night light")
        }
        SettingCard {
            iconName: "help-about"
            title: i18n("Version")
            subtitle: i18n("Without a chevron, with a label inside")
            chevron: false
            QQC2.Label { text: "6.4.0"; color: Style.subText }
        }
        SettingCard {
            iconName: "preferences-system-network"
            maskIcon: false
            title: i18n("Network")
            subtitle: i18n("maskIcon: false keeps the icon's own colours")
        }
    }

    Sample {
        title: "SectionLabel"
        description: i18n("The title above a group of cards. first: true drops the room above it.")
        code: `
            SectionLabel { text: i18n("Related") }
            SettingCard { … }`
        SectionLabel { first: true; text: i18n("Related settings") }
        SettingCard { iconName: "preferences-desktop-sound"; title: i18n("Sound") }
    }

    Sample {
        title: "SwitchCard"
        description: i18n("A card with a switch; a click anywhere on the card toggles it.")
        code: `SwitchCard { title: i18n("Wi-Fi"); isOn: wifi; onSwitched: on => wifi = on }`
        SwitchCard {
            objectName: "wifiCard"
            iconName: "network-wireless"
            title: i18n("Wi-Fi")
            subtitle: page.wifi ? i18n("Connected to Test network") : i18n("Off")
            isOn: page.wifi
            onSwitched: on => page.wifi = on
        }
    }

    Sample {
        title: "ComboCard"
        description: i18n("A card with a drop-down list; the list is a native menu. Entries may have an icon (icon in the model).")
        code: `
            ComboCard {
                title: i18n("Colours")
                model: [{ text: i18n("Light"), value: "light", icon: "weather-clear" }, …]
                value: theme
                onActivated: v => theme = v
            }`
        ComboCard {
            objectName: "themeCard"
            iconName: "color-management"
            title: i18n("Colours")
            subtitle: i18n("Chosen: %1", page.theme)
            model: [{ text: i18n("Light"), value: "light", icon: "weather-clear" },
                    { text: i18n("Dark"), value: "dark", icon: "weather-clear-night" },
                    { text: i18n("Follow the time of day"), value: "auto", icon: "clock" }]
            value: page.theme
            onActivated: v => page.theme = v
        }
    }

    Sample {
        title: "SliderCard"
        description: i18n("A card with a slider: moved() while dragging (for a live preview), changed() when let go. The mouse wheel scrolls the page unless the slider was clicked first (WheelGuard).")
        code: `
            SliderCard {
                title: i18n("Volume"); from: 0; to: 100
                value: volume; valueText: Math.round(volume) + " %"
                onMoved: v => volume = v
            }`
        SliderCard {
            objectName: "volumeCard"
            iconName: "audio-volume-high"
            title: i18n("Volume")
            from: 0
            to: 100
            value: page.volume
            valueText: Math.round(page.volume) + " %"
            onMoved: v => page.volume = v
        }
        SliderCard {
            iconName: "speedometer"
            title: i18n("Animation speed")
            subtitle: i18n("With words at both ends")
            from: 0
            to: 10
            value: 5
            fromText: i18n("Slow")
            toText: i18n("Fast")
        }
    }

    Sample {
        title: "WheelGuard"
        description: i18n("Put inside a slider or spin box: scrolling down a page must never change a setting by accident. The cards above already have it.")
        code: `Slider { WheelGuard {} … }`
        QQC2.Slider {
            WheelGuard {}
            from: 0
            to: 100
            value: 30
            Layout.preferredWidth: Kirigami.Units.gridUnit * 14
        }
    }

    Sample {
        title: "SpinCard"
        description: i18n("A card with a number field and arrows; suffix after the number.")
        code: `SpinCard { title: i18n("Delay"); from: 100; to: 5000; stepSize: 100; value: delay; suffix: " ms"; onChanged: v => delay = v }`
        SpinCard {
            iconName: "chronometer"
            title: i18n("Delay")
            from: 100
            to: 5000
            stepSize: 100
            value: page.delay
            suffix: " ms"
            onChanged: v => page.delay = v
        }
    }

    Sample {
        title: "TextCard"
        description: i18n("A card with a text field; accepted() when done (Enter or leaving the field). password: true hides what is typed.")
        code: `TextCard { title: i18n("Computer name"); text: name; onAccepted: t => name = t }`
        TextCard {
            iconName: "computer"
            title: i18n("Computer name")
            subtitle: page.name
            text: page.name
            onAccepted: t => page.name = t
        }
        TextCard {
            iconName: "lock"
            title: i18n("Password")
            placeholder: i18n("Not set")
            password: true
        }
    }

    Sample {
        title: "ColorCard"
        description: i18n("A card with a colour swatch; a click opens the colour picker.")
        code: `ColorCard { title: i18n("Highlight"); color: highlight; onPicked: c => highlight = c }`
        ColorCard {
            iconName: "color-picker"
            title: i18n("Highlight")
            subtitle: String(page.highlight)
            color: page.highlight
            onPicked: c => page.highlight = c
        }
    }

    Sample {
        title: "PathCard"
        description: i18n("A card that shows a folder or file and lets the user pick another (folder: false for a file, with nameFilters).")
        code: `
            PathCard { title: i18n("Downloads"); path: folder; onPicked: p => folder = p }
            PathCard { folder: false; nameFilters: ["Images (*.png *.jpg)"]; … }`
        PathCard {
            iconName: "folder-download"
            title: i18n("Downloads")
            path: page.folder
            onPicked: p => page.folder = p
        }
    }

    Sample {
        title: "RadioCard"
        description: i18n("A choice between a few options shown at once, when each needs a line of explanation. Without a title the options are a card of their own.")
        code: `
            RadioCard {
                title: i18n("Focus")
                model: [{ value: "click", text: i18n("Click to focus"), subtitle: … }, …]
                value: focusMode
                onActivated: v => focusMode = v
            }`
        RadioCard {
            objectName: "focusCard"
            iconName: "input-mouse"
            title: i18n("Window focus")
            subtitle: i18n("How a window becomes the active one")
            model: [{ value: "click", text: i18n("Click to focus"), subtitle: i18n("A window becomes active when you click it") },
                    { value: "hover", text: i18n("Focus follows the mouse"), subtitle: i18n("The window under the pointer is active") },
                    { value: "strict", text: i18n("Focus under the mouse"), subtitle: i18n("Strictly the window under the pointer") }]
            value: page.focusMode
            onActivated: v => page.focusMode = v
        }
    }

    Sample {
        title: "ExpanderCard"
        description: i18n("A card that opens downwards with the settings that depend on it, drawn flat and indented. switchable puts a switch into its header.")
        code: `
            ExpanderCard {
                title: i18n("Night light"); switchable: true
                isOn: night; onSwitched: on => night = on
                SliderCard { title: i18n("Warmth"); … }
                ComboCard { title: i18n("From"); … }
            }`
        ExpanderCard {
            objectName: "nightCard"
            iconName: "redshift-status-on"
            title: i18n("Night light")
            subtitle: page.nightLight ? i18n("On") : i18n("Off")
            switchable: true
            isOn: page.nightLight
            onSwitched: on => page.nightLight = on
            SliderCard {
                title: i18n("Warmth")
                from: 2500
                to: 6500
                stepSize: 100
                value: page.warmth
                valueText: Math.round(page.warmth) + " K"
                onMoved: v => page.warmth = v
            }
            ComboCard {
                title: i18n("Turn on")
                model: [{ text: i18n("At sunset"), value: "sunset" }, { text: i18n("At a set time"), value: "time" }, { text: i18n("Always"), value: "always" }]
                value: page.nightFrom
                onActivated: v => page.nightFrom = v
            }
        }
    }
    Item { implicitHeight: Kirigami.Units.gridUnit }
}
