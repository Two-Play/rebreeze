/*
    An action of the selected search result (Open, Pin to Start …): icon,
    text and, where there is one, its key. A button for the keyboard and for
    screen readers; hover, press and the focus ring are those of the panel
    buttons (PanelHighlight.qml).
    SPDX-License-Identifier: LGPL-2.1-or-later
*/
import QtQuick
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import org.kde.plasma.components as PlasmaComponents3

Item {
    id: action

    property string text
    property var iconSource
    // the key that does the same from the search field ("Ctrl+Enter")
    property string hint
    signal activated()
    // keys the action does not use itself
    signal keyPressed(var event)

    implicitHeight: Math.max(Kirigami.Units.iconSizes.small, label.implicitHeight) + Kirigami.Units.smallSpacing * 2 + 6

    Accessible.role: Accessible.Button
    Accessible.name: hint === "" ? text : text + ", " + hint
    Accessible.onPressAction: activated()

    Keys.onPressed: event => {
        if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter || event.key === Qt.Key_Space) {
            action.activated();
            event.accepted = true;
        } else {
            action.keyPressed(event);
        }
    }

    PanelHighlight {
        hovered: area.containsMouse
        pressed: area.pressed
        focused: action.activeFocus
    }
    RowLayout {
        anchors {
            left: parent.left; right: parent.right; verticalCenter: parent.verticalCenter
            leftMargin: Kirigami.Units.largeSpacing + 3; rightMargin: Kirigami.Units.largeSpacing + 3
        }
        spacing: Kirigami.Units.largeSpacing

        Kirigami.Icon {
            Layout.preferredWidth: Kirigami.Units.iconSizes.small
            Layout.preferredHeight: Kirigami.Units.iconSizes.small
            source: action.iconSource
            animated: false
        }
        PlasmaComponents3.Label {
            id: label
            Layout.fillWidth: true
            text: action.text
            textFormat: Text.PlainText
            elide: Text.ElideRight
            maximumLineCount: 1
        }
        PlasmaComponents3.Label {
            visible: text !== ""
            text: action.hint
            textFormat: Text.PlainText
            font: Kirigami.Theme.smallFont
            opacity: 0.6
        }
    }
    MouseArea {
        id: area
        anchors.fill: parent
        hoverEnabled: true
        onClicked: action.activated()
    }
}
