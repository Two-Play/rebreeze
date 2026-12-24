/*
    The app's own title bar (when chosen in the settings): icon and name on
    the left, the window buttons on the right (WindowButtons); dragging
    moves the window, a double click maximizes it. Anything put inside sits
    between the name and the window buttons.

    TitleBar { window: win; visible: win.ownFrame; Layout.fillWidth: true }

    The icon is the app's window icon (QGuiApplication::setWindowIcon) unless
    iconSource is set; the name is the window's title unless title is set.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami

Item {
    id: bar

    required property var window
    // a theme icon's name, a file or a QIcon; default: the app's icon
    property var iconSource: Kirigami.Settings.applicationWindowIcon
    property string title: window ? window.title : ""
    // own content between the name and the window buttons
    default property alias content: extra.data
    readonly property alias windowButtons: windowButtons

    implicitHeight: Kirigami.Units.gridUnit * 2
    Accessible.role: Accessible.TitleBar
    Accessible.name: title

    TapHandler {
        acceptedButtons: Qt.LeftButton
        onDoubleTapped: bar.window.toggleMaximized()
    }
    DragHandler {
        target: null
        onActiveChanged: if (active) bar.window.startSystemMove()
    }

    RowLayout {
        anchors.left: parent.left
        anchors.leftMargin: Kirigami.Units.largeSpacing
        anchors.right: windowButtons.left
        anchors.verticalCenter: parent.verticalCenter
        spacing: Kirigami.Units.largeSpacing
        Kirigami.Icon {
            objectName: "titleBarIcon"
            source: bar.iconSource
            visible: !!bar.iconSource
            Layout.preferredWidth: Kirigami.Units.iconSizes.small
            Layout.preferredHeight: Kirigami.Units.iconSizes.small
        }
        QQC2.Label {
            text: bar.title
            textFormat: Text.PlainText
            elide: Text.ElideRight
            font.pointSize: Kirigami.Theme.smallFont.pointSize
            Layout.fillWidth: extra.children.length === 0
        }
        RowLayout {
            id: extra
            visible: children.length > 0
            Layout.fillWidth: true
        }
    }

    WindowButtons {
        id: windowButtons
        window: bar.window
        anchors.right: parent.right
        anchors.top: parent.top
        height: parent.height
    }
}
