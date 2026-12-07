/*
    Small flat button with a hairline border, like "All apps ›" in Windows 11.
    The icon sits after the text ("All apps ›") or before it ("‹ Back").
    SPDX-License-Identifier: LGPL-2.1-or-later
*/
import QtQuick
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import org.kde.plasma.components as PlasmaComponents3

Rectangle {
    id: button

    property string text
    property string iconName
    property bool iconFirst: false
    signal clicked()

    implicitWidth: row.implicitWidth + Kirigami.Units.largeSpacing * 2
    implicitHeight: Kirigami.Units.gridUnit * 1.5
    radius: Kirigami.Units.cornerRadius + 1
    color: area.pressed ? root.pressFill : area.containsMouse ? Qt.alpha(Kirigami.Theme.textColor, 0.09) : root.hoverFill
    border.width: activeFocus ? 2 : 1
    border.color: activeFocus ? root.accent : root.hairline

    activeFocusOnTab: true
    Accessible.role: Accessible.Button
    Accessible.name: text
    Keys.onPressed: event => {
        if (event.key === Qt.Key_Space || event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
            button.clicked();
            event.accepted = true;
        }
    }

    RowLayout {
        id: row
        anchors.centerIn: parent
        spacing: Kirigami.Units.smallSpacing
        layoutDirection: button.iconFirst ? Qt.RightToLeft : Qt.LeftToRight
        PlasmaComponents3.Label {
            text: button.text
            font: Kirigami.Theme.smallFont
        }
        Kirigami.Icon {
            visible: button.iconName !== ""
            Layout.preferredWidth: Kirigami.Units.iconSizes.small
            Layout.preferredHeight: Kirigami.Units.iconSizes.small
            source: button.iconName
            isMask: true
            color: Kirigami.Theme.textColor
        }
    }

    MouseArea {
        id: area
        anchors.fill: parent
        hoverEnabled: true
        onClicked: button.clicked()
    }
}
