/*
    A category on the home page: a rounded block with its first apps and its
    name. A click on an app starts it, a click anywhere else opens the list of
    the category (as the category view of Windows 11).
    SPDX-License-Identifier: LGPL-2.1-or-later
*/
import QtQuick

import org.kde.kirigami as Kirigami
import org.kde.plasma.components as PlasmaComponents3

Item {
    id: block

    property string title
    // the apps of the category
    property var apps: null
    readonly property int preview: 4
    signal opened()

    implicitHeight: card.height + name.implicitHeight + Kirigami.Units.smallSpacing
    activeFocusOnTab: true
    Accessible.role: Accessible.Button
    Accessible.name: title

    Rectangle {
        id: card
        width: parent.width
        height: icons.cell * 2 + Kirigami.Units.smallSpacing * 3
        radius: Kirigami.Units.cornerRadius + 4
        color: area.pressed ? root.pressFill : area.containsMouse ? Qt.alpha(Kirigami.Theme.textColor, 0.09) : root.hoverFill
        border.width: block.activeFocus ? 2 : 1
        border.color: block.activeFocus ? root.accent : root.hairline

        MouseArea {
            id: area
            anchors.fill: parent
            hoverEnabled: true
            onClicked: block.opened()
        }

        Grid {
            id: icons
            readonly property int cell: Kirigami.Units.iconSizes.medium + Kirigami.Units.smallSpacing * 2
            anchors.centerIn: parent
            columns: 2
            Repeater {
                model: block.apps
                delegate: Loader {
                    id: slot
                    required property int index
                    required property var model
                    active: index < block.preview
                    visible: active
                    sourceComponent: Rectangle {
                        width: icons.cell
                        height: width
                        radius: Kirigami.Units.cornerRadius + 2
                        color: app.pressed ? root.pressFill : app.containsMouse ? root.hoverFill : "transparent"
                        Accessible.role: Accessible.Button
                        Accessible.name: slot.model.display || ""

                        Kirigami.Icon {
                            anchors.centerIn: parent
                            width: Kirigami.Units.iconSizes.medium
                            height: width
                            source: slot.model.decoration
                        }
                        MouseArea {
                            id: app
                            anchors.fill: parent
                            hoverEnabled: true
                            acceptedButtons: Qt.LeftButton | Qt.RightButton
                            onClicked: mouse => {
                                if (mouse.button === Qt.RightButton)
                                    menu.showContextMenu(app, mouse.x, mouse.y, menu.pinEntries(slot.model.favoriteId || ""),
                                                         slot.model.actionList || [], block.apps, slot.index);
                                else if (block.apps.trigger(slot.index, "", null))
                                    menu.launched();
                            }
                        }
                        PlasmaComponents3.ToolTip {
                            text: slot.model.display || ""
                            visible: app.containsMouse
                        }
                    }
                }
            }
        }
    }
    PlasmaComponents3.Label {
        id: name
        anchors { top: card.bottom; topMargin: Kirigami.Units.smallSpacing }
        width: parent.width
        horizontalAlignment: Text.AlignHCenter
        text: block.title
        elide: Text.ElideRight
        MouseArea {
            anchors.fill: parent
            onClicked: block.opened()
        }
    }
}
