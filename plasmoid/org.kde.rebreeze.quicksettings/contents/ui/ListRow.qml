/*
    Row of a detail list: icon, title, status; an accent pill marks the
    current entry (like the navigation of the ReBreeze apps).
    SPDX-License-Identifier: LGPL-2.1-or-later
*/
import QtQuick
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import org.kde.plasma.components as PlasmaComponents3

Item {
    id: row

    property string iconName
    property string title
    property string subtitle
    property bool current
    property bool busy
    default property alias extra: extraArea.data
    signal clicked()

    implicitHeight: content.implicitHeight + Kirigami.Units.smallSpacing * 2
    height: visible ? implicitHeight : 0
    width: ListView.view ? ListView.view.width : implicitWidth
    Accessible.role: Accessible.ListItem
    Accessible.name: title + (subtitle ? ", " + subtitle : "")
    Accessible.focusable: true
    Accessible.onPressAction: row.clicked()

    // keyboard: Tab reaches the row, Space/Enter/Return activate it. A field
    // inside the row (a password) keeps its own keys: those events never reach here.
    activeFocusOnTab: true
    Keys.onPressed: event => {
        // only when the row itself has the focus, not a field inside it
        if (row.activeFocus && (event.key === Qt.Key_Return || event.key === Qt.Key_Enter || event.key === Qt.Key_Space)) {
            row.clicked();
            event.accepted = true;
        }
    }

    Rectangle {
        anchors.fill: parent
        radius: Kirigami.Units.cornerRadius + 2
        color: area.pressed ? Qt.alpha(Kirigami.Theme.textColor, 0.10)
             : area.containsMouse || row.current ? Qt.alpha(Kirigami.Theme.textColor, row.current ? 0.08 : 0.06)
             : "transparent"
        Behavior on color { ColorAnimation { duration: Kirigami.Units.shortDuration } }
    }
    Rectangle {
        visible: row.current
        anchors { left: parent.left; verticalCenter: parent.verticalCenter }
        width: 3
        height: parent.height * 0.45
        radius: 1.5
        color: root.accent
    }
    FocusRing { visible: row.activeFocus }
    MouseArea {
        id: area
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: row.clicked()
    }

    ColumnLayout {
        id: content
        anchors {
            left: parent.left; right: parent.right; verticalCenter: parent.verticalCenter
            leftMargin: Kirigami.Units.largeSpacing; rightMargin: Kirigami.Units.smallSpacing
        }
        spacing: Kirigami.Units.smallSpacing

        RowLayout {
            spacing: Kirigami.Units.largeSpacing
            Kirigami.Icon {
                Layout.preferredWidth: Kirigami.Units.iconSizes.smallMedium
                Layout.preferredHeight: Kirigami.Units.iconSizes.smallMedium
                source: row.iconName
            }
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 0
                PlasmaComponents3.Label {
                    Layout.fillWidth: true
                    text: row.title
                    textFormat: Text.PlainText
                    elide: Text.ElideRight
                }
                PlasmaComponents3.Label {
                    Layout.fillWidth: true
                    visible: text !== ""
                    text: row.subtitle
                    textFormat: Text.PlainText
                    elide: Text.ElideRight
                    font: Kirigami.Theme.smallFont
                    opacity: 0.7
                }
            }
            PlasmaComponents3.BusyIndicator {
                visible: row.busy
                running: visible
                Layout.preferredWidth: Kirigami.Units.iconSizes.smallMedium
                Layout.preferredHeight: Kirigami.Units.iconSizes.smallMedium
            }
        }
        // e.g. a password field
        ColumnLayout {
            id: extraArea
            Layout.fillWidth: true
            visible: children.length > 0 && visibleChildren.length > 0
        }
    }
}
