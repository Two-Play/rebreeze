/*
    A small picture of the desktop in a ReBreeze scheme: a window with
    its navigation, a selected entry and an accent button over a soft
    wallpaper, and the floating panel with a centred start button below.
    The colours come from the scheme file itself.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import ReBreeze.Installer
import ReBreeze.Ui

Item {
    id: preview
    property string accent: "Eisblau"
    property bool light: false
    property bool showPanel: true
    readonly property var colors: Installer.scheme(accent, light)
    readonly property real u: Math.min(width / 32, height / 20)

    Behavior on opacity { NumberAnimation { duration: Style.fast } }

    // wallpaper
    Rectangle {
        anchors.fill: parent
        radius: Style.radius
        clip: true
        gradient: Gradient {
            orientation: Gradient.Horizontal
            GradientStop { position: 0; color: preview.light ? "#c9d6ea" : "#1b2535" }
            GradientStop { position: 1; color: Qt.tint(preview.light ? "#e8dcea" : "#2a1f33", Style.alpha(preview.colors.accent, 0.25)) }
        }

        // the window
        Rectangle {
            id: window
            x: preview.u * 3; y: preview.u * 2
            width: preview.u * 26; height: preview.u * 13
            radius: preview.u * 0.7
            color: preview.colors.window
            border.color: Style.alpha(preview.colors.text, 0.12)
            Behavior on color { ColorAnimation { duration: Style.animDuration } }

            // window buttons on the right
            Row {
                anchors.right: parent.right; anchors.top: parent.top
                anchors.margins: preview.u * 0.6
                spacing: preview.u * 0.8
                Repeater {
                    model: 3
                    Rectangle { width: preview.u * 0.7; height: width; radius: width / 2; color: Style.alpha(preview.colors.text, 0.45) }
                }
            }
            // navigation
            Column {
                x: preview.u; y: preview.u * 2.2
                spacing: preview.u * 0.6
                Repeater {
                    model: 5
                    Rectangle {
                        required property int index
                        width: preview.u * 6; height: preview.u * 1.1
                        radius: preview.u * 0.3
                        color: index === 1 ? Style.alpha(preview.colors.text, 0.1) : "transparent"
                        Rectangle {
                            visible: parent.index === 1
                            width: preview.u * 0.25; height: parent.height * 0.6
                            anchors.verticalCenter: parent.verticalCenter
                            radius: width / 2
                            color: preview.colors.accent
                        }
                        Rectangle {
                            x: preview.u * 0.8; anchors.verticalCenter: parent.verticalCenter
                            width: preview.u * (3 + (parent.index * 7) % 3); height: preview.u * 0.35
                            radius: height / 2
                            color: Style.alpha(preview.colors.text, 0.5)
                        }
                    }
                }
            }
            // content surface with cards
            Rectangle {
                x: preview.u * 8; y: preview.u * 2
                width: parent.width - x - preview.u * 0.6; height: parent.height - y - preview.u * 0.6
                radius: preview.u * 0.5
                color: preview.colors.view
                Behavior on color { ColorAnimation { duration: Style.animDuration } }
                Column {
                    x: preview.u; y: preview.u
                    spacing: preview.u * 0.6
                    Rectangle { width: preview.u * 7; height: preview.u * 0.7; radius: height / 2; color: Style.alpha(preview.colors.text, 0.8) }
                    Repeater {
                        model: 3
                        Rectangle {
                            required property int index
                            width: preview.u * 15.4; height: preview.u * 1.8
                            radius: preview.u * 0.3
                            color: Style.alpha(preview.colors.text, preview.light ? 0.04 : 0.06)
                            Rectangle {
                                x: preview.u * 0.6; anchors.verticalCenter: parent.verticalCenter
                                width: preview.u * (5 + parent.index * 2); height: preview.u * 0.35; radius: height / 2
                                color: Style.alpha(preview.colors.text, 0.45)
                            }
                            // a switch: on in the accent colour
                            Rectangle {
                                anchors.right: parent.right; anchors.rightMargin: preview.u * 0.6
                                anchors.verticalCenter: parent.verticalCenter
                                width: preview.u * 1.8; height: preview.u * 0.9; radius: height / 2
                                color: parent.index !== 1 ? preview.colors.accent : "transparent"
                                border.color: parent.index !== 1 ? "transparent" : Style.alpha(preview.colors.text, 0.5)
                                Rectangle {
                                    width: parent.height * 0.6; height: width; radius: width / 2
                                    anchors.verticalCenter: parent.verticalCenter
                                    x: parent.parent.index !== 1 ? parent.width - width - parent.height * 0.2 : parent.height * 0.2
                                    color: parent.parent.index !== 1 ? preview.colors.window : Style.alpha(preview.colors.text, 0.6)
                                }
                            }
                        }
                    }
                    // the accent button
                    Rectangle {
                        width: preview.u * 4.5; height: preview.u * 1.3; radius: preview.u * 0.3
                        color: preview.colors.accent
                        Behavior on color { ColorAnimation { duration: Style.animDuration } }
                    }
                }
            }
        }

        // the floating panel with the centred start button and apps
        Rectangle {
            visible: preview.showPanel
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.bottom: parent.bottom
            anchors.bottomMargin: preview.u * 0.6
            width: preview.u * 30; height: preview.u * 2.2
            radius: preview.u * 0.6
            color: Style.alpha(preview.colors.window, 0.85)
            border.color: Style.alpha(preview.colors.text, 0.1)
            Row {
                anchors.centerIn: parent
                spacing: preview.u * 0.7
                Repeater {
                    model: 6
                    Rectangle {
                        required property int index
                        width: preview.u * 1.3; height: width; radius: preview.u * 0.3
                        color: index === 0 ? preview.colors.accent : Style.alpha(preview.colors.text, 0.25 + (index % 3) * 0.1)
                        // the active app's pill
                        Rectangle {
                            visible: parent.index === 2
                            anchors.horizontalCenter: parent.horizontalCenter
                            anchors.top: parent.bottom; anchors.topMargin: preview.u * 0.2
                            width: preview.u * 0.8; height: preview.u * 0.2; radius: height / 2
                            color: preview.colors.accent
                        }
                    }
                }
            }
        }
    }
}
