/*
    Appearance: light or dark, the accent colour and the sound theme, with
    a picture of the desktop that follows every choice at once.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import ReBreeze.Installer
import ReBreeze.Ui

ScrollPage {
    id: page
    objectName: "lookPage"

    PageTitle {
        title: i18n("Appearance")
        subtitle: i18n("Everything here can be changed later in the settings.")
    }

    SectionLabel { text: i18n("Mode"); first: true }
    RowLayout {
        Layout.fillWidth: true
        spacing: Kirigami.Units.largeSpacing
        Repeater {
            model: [{ light: false, name: i18n("Dark") }, { light: true, name: i18n("Light") }]
            PreviewTile {
                id: tile
                required property var modelData
                objectName: modelData.light ? "lightTile" : "darkTile"
                name: modelData.name
                current: win.light === modelData.light
                implicitHeight: Kirigami.Units.gridUnit * 10
                onClicked: win.light = modelData.light
                SchemePreview {
                    anchors.fill: parent
                    accent: win.accent
                    light: tile.modelData.light
                }
            }
        }
    }

    SectionLabel { text: i18n("Accent colour") }
    Card {
        RowLayout {
            Layout.fillWidth: true
            spacing: Kirigami.Units.gridUnit
            Repeater {
                model: win.accents
                QQC2.AbstractButton {
                    id: swatch
                    required property var modelData
                    readonly property var colors: Installer.scheme(modelData.id, win.light)
                    readonly property bool chosen: win.accent === modelData.id
                    objectName: "accent-" + modelData.id
                    Layout.fillWidth: true
                    hoverEnabled: true
                    activeFocusOnTab: true
                    Accessible.name: modelData.name
                    Accessible.role: Accessible.RadioButton
                    Accessible.checked: chosen
                    onClicked: win.accent = modelData.id
                    implicitHeight: column.implicitHeight
                    contentItem: ColumnLayout {
                        id: column
                        spacing: Kirigami.Units.smallSpacing
                        Rectangle {
                            Layout.alignment: Qt.AlignHCenter
                            implicitWidth: Kirigami.Units.gridUnit * 2.6
                            implicitHeight: implicitWidth
                            radius: width / 2
                            color: "transparent"
                            border.width: 2
                            border.color: swatch.chosen ? Style.text : swatch.hovered ? Style.alpha(Style.text, 0.3) : "transparent"
                            Behavior on border.color { ColorAnimation { duration: Style.fast } }
                            Rectangle {
                                anchors.fill: parent
                                anchors.margins: 4
                                radius: width / 2
                                color: swatch.colors.accent
                                Kirigami.Icon {
                                    anchors.centerIn: parent
                                    visible: swatch.chosen
                                    width: Kirigami.Units.iconSizes.small; height: width
                                    source: "checkmark"
                                    isMask: true
                                    color: Style.luminance(swatch.colors.accent) > 0.45 ? "#1a1a1a" : "white"
                                }
                            }
                        }
                        QQC2.Label {
                            Layout.alignment: Qt.AlignHCenter
                            text: swatch.modelData.name
                            font.bold: swatch.chosen
                        }
                    }
                }
            }
        }
    }

    SectionLabel { text: i18n("Sounds") }
    Notice {
        visible: !Installer.system.sounds
        type: "info"
        text: i18n("The sound tools (python3-numpy, ffmpeg) are missing: your current sounds stay.")
    }
    Rectangle {
        Layout.fillWidth: true
        implicitHeight: sounds.implicitHeight
        radius: Style.radius
        color: Style.card
        border.color: Style.cardBorder
        enabled: !!Installer.system.sounds
        opacity: enabled ? 1 : 0.6
        ColumnLayout {
            id: sounds
            width: parent.width
            spacing: 0
            Repeater {
                model: [
                    { value: "glas", text: i18n("Glass"), subtitle: i18n("Bright and short") },
                    { value: "tiefe", text: i18n("Depth"), subtitle: i18n("Full, with some bass") },
                    { value: "aura", text: i18n("Aura"), subtitle: i18n("Round and airy") }
                ]
                SettingCard {
                    id: option
                    required property var modelData
                    required property int index
                    objectName: "sound-" + modelData.value
                    flat: true
                    chevron: false
                    iconName: "audio-volume-high"
                    title: modelData.text
                    subtitle: modelData.subtitle
                    onClicked: win.sound = modelData.value
                    Accessible.role: Accessible.RadioButton
                    Accessible.checked: win.sound === modelData.value
                    RowLayout {
                        spacing: Kirigami.Units.smallSpacing
                        QQC2.ToolButton {
                            icon.name: Installer.preparingSound === option.modelData.value ? "chronometer" : "media-playback-start"
                            enabled: Installer.preparingSound === ""
                            text: i18n("Listen")
                            display: QQC2.AbstractButton.IconOnly
                            QQC2.ToolTip.text: text
                            QQC2.ToolTip.visible: hovered
                            onClicked: Installer.playSound(option.modelData.value)
                        }
                        QQC2.RadioButton {
                            checked: win.sound === option.modelData.value
                            onClicked: win.sound = option.modelData.value
                            Accessible.name: option.title
                        }
                    }
                    Rectangle {
                        parent: option
                        visible: option.index > 0
                        width: option.width; height: 1
                        color: Style.separator
                    }
                }
            }
        }
    }
}
