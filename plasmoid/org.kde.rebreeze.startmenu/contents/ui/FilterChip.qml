/*
    A chip of the search filter (All, Apps, Documents, Settings): the chosen
    one is filled with the accent colour. Hover, press and the keyboard focus
    ring are those of the panel buttons (PanelHighlight.qml).
    SPDX-License-Identifier: LGPL-2.1-or-later
*/
import QtQuick
import org.kde.kirigami as Kirigami
import org.kde.plasma.components as PlasmaComponents3

Item {
    id: chip

    property string text
    property bool checked: false
    // a plain button (not one of a set to choose from)
    property bool button: false
    signal clicked()
    // keys the chip does not use itself
    signal keyPressed(var event)

    implicitWidth: label.implicitWidth + Kirigami.Units.largeSpacing * 3 + 6
    implicitHeight: Math.round(Kirigami.Units.gridUnit * 1.5) + 6

    Accessible.role: button ? Accessible.Button : Accessible.RadioButton
    Accessible.name: text
    Accessible.checkable: !button
    Accessible.checked: checked
    Accessible.onPressAction: clicked()

    Keys.onPressed: event => {
        if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter || event.key === Qt.Key_Space) {
            chip.clicked();
            event.accepted = true;
        } else {
            chip.keyPressed(event);
        }
    }

    Rectangle {
        anchors.fill: parent
        anchors.margins: 3
        radius: 6
        color: chip.checked ? root.accent : "transparent"
        border.width: chip.checked ? 0 : 1
        border.color: root.hairline
    }
    PanelHighlight {
        hovered: area.containsMouse && !chip.checked
        pressed: area.pressed
        focused: chip.activeFocus
    }
    PlasmaComponents3.Label {
        id: label
        anchors.centerIn: parent
        text: chip.text
        textFormat: Text.PlainText
        color: chip.checked ? root.onAccent : Kirigami.Theme.textColor
    }
    MouseArea {
        id: area
        anchors.fill: parent
        hoverEnabled: true
        onClicked: chip.clicked()
    }
}
