/*
    The Style tokens: every colour, surface, radius, size and duration,
    shown with its current value, plus Palette and Icons.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import ReBreeze.Ui
import ReBreeze.Ui.Native

ScrollPage {
    id: page

    readonly property int columns: columnWidth > Kirigami.Units.gridUnit * 34 ? 2 : 1

    component Swatches: GridLayout {
        Layout.fillWidth: true
        columns: page.columns
        columnSpacing: Kirigami.Units.gridUnit
        rowSpacing: Kirigami.Units.smallSpacing * 2
    }

    PageTitle {
        title: i18n("Colours and sizes")
        subtitle: i18n("Use these values instead of colours and numbers of your own")
    }

    Sample {
        title: "Style"
        description: i18n("A singleton with the shared look. Colours come from the colour scheme; only the surfaces are mixed on top of it. Spacing and icon sizes still come from Kirigami.Units.")
        code: `
            import ReBreeze.Ui
            Rectangle {
                color: Style.card
                border.color: Style.cardBorder
                radius: Style.radius
                Label { color: Style.subText }
            }`
        SectionLabel { first: true; text: i18n("Text and accent") }
        Swatches {
            Swatch { name: "text"; color: Style.text; isText: true }
            Swatch { name: "subText"; color: Style.subText; isText: true }
            Swatch { name: "accent"; color: Style.accent }
            Swatch { name: "accentText"; color: Style.accentText }
            Swatch { name: "positive"; color: Style.positive }
            Swatch { name: "neutral"; color: Style.neutral }
            Swatch { name: "negative"; color: Style.negative }
            Swatch { name: "accentSoft"; color: Style.accentSoft }
        }
        SectionLabel { text: i18n("Surfaces") }
        Swatches {
            Swatch { name: "window"; color: Style.window }
            Swatch { name: "content"; color: Style.content }
            Swatch { name: "card"; color: Style.card }
            Swatch { name: "cardHover"; color: Style.cardHover }
            Swatch { name: "cardPressed"; color: Style.cardPressed }
            Swatch { name: "cardBorder"; color: Style.cardBorder }
            Swatch { name: "field"; color: Style.field }
            Swatch { name: "fieldBorder"; color: Style.fieldBorder }
            Swatch { name: "track"; color: Style.track }
            Swatch { name: "raised"; color: Style.raised }
            Swatch { name: "chip"; color: Style.chip }
            Swatch { name: "chipHover"; color: Style.chipHover }
        }
        SectionLabel { text: i18n("Navigation and selection") }
        Swatches {
            Swatch { name: "navHover"; color: Style.navHover }
            Swatch { name: "navSelected"; color: Style.navSelected }
            Swatch { name: "selected"; color: Style.selected }
            Swatch { name: "selectedHover"; color: Style.selectedHover }
            Swatch { name: "selectedBorder"; color: Style.selectedBorder }
            Swatch { name: "dropTarget"; color: Style.dropTarget }
        }
    }

    Sample {
        title: i18n("Radii")
        description: i18n("Style.radiusSmall for chips and swatches, Style.radius for cards and buttons, Style.radiusLarge for the content surface and dialogs.")
        row: true
        Repeater {
            model: [{ n: "radiusSmall", r: Style.radiusSmall }, { n: "radius", r: Style.radius }, { n: "radiusLarge", r: Style.radiusLarge }]
            delegate: ColumnLayout {
                required property var modelData
                spacing: Kirigami.Units.smallSpacing
                Rectangle {
                    implicitWidth: Kirigami.Units.gridUnit * 5
                    implicitHeight: Kirigami.Units.gridUnit * 3
                    radius: modelData.r
                    color: Style.card
                    border.color: Style.accent
                }
                QQC2.Label {
                    text: modelData.n + " · " + modelData.r + " px"
                    color: Style.subText
                    font: Kirigami.Theme.smallFont
                }
            }
        }
        Item { Layout.fillWidth: true }
    }

    Sample {
        title: i18n("Sizes and motion")
        description: i18n("The fixed sizes of the frame and the two durations of every animation.")
        code: `
            Behavior on opacity { NumberAnimation { duration: Style.animDuration } }
            Behavior on color { ColorAnimation { duration: Style.fast } }`
        InfoRow { label: "sidebarWidth"; value: Style.sidebarWidth + " px" }
        InfoRow { label: "navHeight"; value: Style.navHeight + " px" }
        InfoRow { label: "rowHeight"; value: Style.rowHeight + " px" }
        InfoRow { label: "pillWidth"; value: Style.pillWidth + " px" }
        InfoRow { label: "titleSize"; value: Style.titleSize.toFixed(1) + " pt" }
        InfoRow { label: "animDuration"; value: Style.animDuration + " ms" }
        InfoRow { label: "fast"; value: Style.fast + " ms" }
        RowLayout {
            spacing: Kirigami.Units.largeSpacing
            Layout.topMargin: Kirigami.Units.smallSpacing
            QQC2.Button {
                objectName: "playMotion"
                text: i18n("Play")
                icon.name: "media-playback-start"
                onClicked: dot.state = dot.state === "" ? "right" : ""
            }
            Item {
                Layout.fillWidth: true
                implicitHeight: Kirigami.Units.gridUnit * 1.5
                Rectangle { anchors.verticalCenter: parent.verticalCenter; width: parent.width; height: 2; color: Style.track }
                Rectangle {
                    id: dot
                    width: Kirigami.Units.gridUnit
                    height: width
                    radius: width / 2
                    color: Style.accent
                    anchors.verticalCenter: parent.verticalCenter
                    x: state === "right" ? parent.width - width : 0
                    Behavior on x { NumberAnimation { duration: Style.animDuration; easing.type: Easing.OutCubic } }
                }
            }
        }
    }

    Sample {
        title: i18n("Helpers")
        description: i18n("Style.alpha() gives a colour another opacity, Style.luminance() tells how light it looks, Style.glassy() makes it see-through while glass is on.")
        code: `
            color: Style.alpha(Style.accent, 0.3)
            color: Style.luminance(bg) > 0.45 ? "black" : "white"
            color: Style.glassy(Style.window, 0.6)`
        row: true
        Repeater {
            model: [0.1, 0.25, 0.5, 0.75, 1]
            delegate: Rectangle {
                required property real modelData
                implicitWidth: Kirigami.Units.gridUnit * 4
                implicitHeight: Kirigami.Units.gridUnit * 2
                radius: Style.radius
                color: Style.alpha(Style.accent, modelData)
                QQC2.Label {
                    anchors.centerIn: parent
                    text: Math.round(parent.modelData * 100) + " %"
                    color: parent.modelData > 0.5 ? Style.accentText : Style.text
                    font: Kirigami.Theme.smallFont
                }
            }
        }
        Item { Layout.fillWidth: true }
    }

    Sample {
        title: "Palette"
        description: i18n("ReBreeze.Ui.Native: the accent colour as the scheme defines it (a light accent on dark schemes, a deeper selection colour), following changes live. Style.accent already uses it.")
        code: `
            import ReBreeze.Ui.Native
            color: Palette.valid ? Palette.accent : Kirigami.Theme.focusColor`
        row: true
        Swatch { name: "accent"; color: Style.accent; Layout.fillWidth: false }
        ColumnLayout {
            spacing: 0
            QQC2.Label { text: "Palette.valid: " + Palette.valid; font: Kirigami.Theme.fixedWidthFont; color: Style.text }
            QQC2.Label { text: "Kirigami.Theme.focusColor: " + Kirigami.Theme.focusColor; font: Kirigami.Theme.fixedWidthFont; color: Style.subText }
        }
        Item { Layout.fillWidth: true }
    }

    Sample {
        title: "Icons"
        description: i18n("ReBreeze.Ui.Native: only a single-colour icon may be tinted. Icons.symbolic() finds the single-colour form, Icons.monochrome() tells whether tinting is safe – a colourful icon tinted becomes a filled square.")
        code: `
            Kirigami.Icon {
                source: Icons.symbolic(name)
                isMask: Icons.monochrome(source)
                color: Style.text
            }`
        row: true
        Repeater {
            model: ["folder-documents", "preferences-desktop-display", "utilities-terminal", "multimedia-player", "image-x-generic"]
            delegate: ColumnLayout {
                required property string modelData
                spacing: Kirigami.Units.smallSpacing
                RowLayout {
                    spacing: Kirigami.Units.smallSpacing
                    Layout.alignment: Qt.AlignHCenter
                    Kirigami.Icon {
                        source: modelData
                        Layout.preferredWidth: Kirigami.Units.iconSizes.medium
                        Layout.preferredHeight: Kirigami.Units.iconSizes.medium
                    }
                    Kirigami.Icon {
                        source: Icons.symbolic(modelData)
                        isMask: Icons.monochrome(source)
                        color: Style.accent
                        Layout.preferredWidth: Kirigami.Units.iconSizes.medium
                        Layout.preferredHeight: Kirigami.Units.iconSizes.medium
                    }
                }
                QQC2.Label {
                    text: Icons.monochrome(Icons.symbolic(modelData)) ? i18n("tinted") : i18n("own colours")
                    color: Style.subText
                    font: Kirigami.Theme.smallFont
                    Layout.alignment: Qt.AlignHCenter
                }
            }
        }
        Item { Layout.fillWidth: true }
    }
    Item { implicitHeight: Kirigami.Units.gridUnit }
}
