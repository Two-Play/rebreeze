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

CategoryPage {
    id: page

    categoryId: "appearance"
    skip: ["kcm_wallpaper", "kcm_colors", "kcm_icons", "kcm_cursortheme", "kcm_soundtheme", "kcm_fonts"]

    function moduleName(id, fallback) {
        return Catalog.module(id).name || fallback;
    }

    header: Component { ColumnLayout {
        spacing: 4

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
                    onClicked: page.moduleClicked("kcm_wallpaper")
                }
            }

            ColumnLayout {
                spacing: Kirigami.Units.smallSpacing
                Layout.fillWidth: true
                Layout.alignment: Qt.AlignTop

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
                            readonly property bool current: Desktop.colorScheme === modelData.id
                            implicitWidth: Kirigami.Units.gridUnit * 2
                            implicitHeight: implicitWidth
                            hoverEnabled: true
                            activeFocusOnTab: true
                            Accessible.name: modelData.name
                            QQC2.ToolTip.visible: hovered
                            QQC2.ToolTip.text: modelData.name
                            QQC2.ToolTip.delay: Kirigami.Units.toolTipDelay
                            onClicked: Desktop.setColorScheme(modelData.id)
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
                                    color: swatch.modelData.color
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
            title: page.moduleName("kcm_wallpaper", i18n("Wallpaper"))
            subtitle: i18n("Image, slideshow or colour")
            onClicked: page.moduleClicked("kcm_wallpaper")
        }
        SettingCard {
            iconName: "fill-color"
            title: page.moduleName("kcm_colors", i18n("Colours"))
            subtitle: i18n("All colour schemes, also from other themes")
            onClicked: page.moduleClicked("kcm_colors")
        }
        SettingCard {
            iconName: "games-config-theme"
            title: page.moduleName("kcm_icons", i18n("Icons"))
            subtitle: Desktop.iconTheme
            onClicked: page.moduleClicked("kcm_icons")
        }
        SettingCard {
            iconName: "input-mouse"
            title: page.moduleName("kcm_cursortheme", i18n("Cursors"))
            subtitle: Desktop.cursorTheme
            onClicked: page.moduleClicked("kcm_cursortheme")
        }
        SettingCard {
            iconName: "font"
            title: page.moduleName("kcm_fonts", i18n("Fonts"))
            onClicked: page.moduleClicked("kcm_fonts")
        }
        SettingCard {
            iconName: "audio-volume-high"
            title: page.moduleName("kcm_soundtheme", i18n("System sounds"))
            subtitle: Desktop.soundTheme
            onClicked: page.moduleClicked("kcm_soundtheme")
        }
        SettingCard {
            iconName: "blurfx"
            title: i18n("Transparency effects")
            subtitle: i18n("Panel, menus and title bars translucent with blur")
            chevron: false
            onClicked: blurSwitch.toggle()
            QQC2.Switch {
                id: blurSwitch
                checked: Desktop.blur
                onToggled: Desktop.blur = checked
                Accessible.name: i18n("Transparency effects")
            }
        }

        QQC2.Label {
            text: i18n("More appearance settings")
            font.weight: Font.DemiBold
            Layout.topMargin: Kirigami.Units.gridUnit
        }
    } }
}
