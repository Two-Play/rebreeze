/*
    The search box: a pill with a hairline border (a bit stronger while it
    has focus), a search icon and a clear button. Arrow keys, Enter and Escape are handled by
    the menu (StartMenu.qml).
    SPDX-License-Identifier: LGPL-2.1-or-later
*/
import QtQuick
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import org.kde.plasma.components as PlasmaComponents3

Rectangle {
    id: field

    property alias text: input.text
    property alias input: input
    property string placeholder
    // every key press, before the text input handles it; set event.accepted
    // to take it over
    signal keyPressed(var event)

    function insertText(t) {
        input.insert(input.cursorPosition, t);
    }
    function clear() {
        input.clear();
    }

    implicitHeight: Kirigami.Units.gridUnit * 2.2
    radius: height / 2
    color: root.darkTheme ? Qt.alpha("black", 0.22) : Qt.alpha("white", 0.65)
    border.width: 1
    border.color: input.activeFocus ? Qt.alpha(Kirigami.Theme.textColor, 0.18) : root.hairline

    RowLayout {
        anchors.fill: parent
        anchors.leftMargin: Kirigami.Units.largeSpacing * 1.5
        anchors.rightMargin: Kirigami.Units.smallSpacing
        spacing: Kirigami.Units.largeSpacing

        Kirigami.Icon {
            Layout.preferredWidth: Kirigami.Units.iconSizes.small
            Layout.preferredHeight: Kirigami.Units.iconSizes.small
            source: "search-symbolic"
            isMask: true
            color: Qt.alpha(Kirigami.Theme.textColor, 0.75)
        }

        TextInput {
            id: input
            Layout.fillWidth: true
            Layout.fillHeight: true
            verticalAlignment: TextInput.AlignVCenter
            color: Kirigami.Theme.textColor
            selectionColor: root.accent
            selectedTextColor: root.onAccent
            font: Kirigami.Theme.defaultFont
            clip: true
            selectByMouse: true
            Accessible.role: Accessible.EditableText
            Accessible.name: field.placeholder
            Accessible.searchEdit: true
            Keys.onPressed: event => field.keyPressed(event)

            PlasmaComponents3.Label {
                anchors.fill: parent
                verticalAlignment: Text.AlignVCenter
                visible: input.text === ""
                text: field.placeholder
                opacity: 0.6
                elide: Text.ElideRight
            }
        }

        PlasmaComponents3.ToolButton {
            visible: input.text !== ""
            Layout.preferredWidth: height
            icon.name: "edit-clear-symbolic"
            display: PlasmaComponents3.AbstractButton.IconOnly
            text: i18n("Clear search")
            focusPolicy: Qt.NoFocus
            onClicked: {
                input.clear();
                input.forceActiveFocus();
            }
        }
    }
}
