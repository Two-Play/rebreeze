/*
    Heading of a section ("Pinned", "Recommended", "All apps") with an
    optional button on the right.
    SPDX-License-Identifier: LGPL-2.1-or-later
*/
import QtQuick
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import org.kde.plasma.components as PlasmaComponents3

RowLayout {
    id: header

    property string title
    property string buttonText
    property string buttonIcon
    property bool buttonIconFirst: false
    property alias button: button
    signal buttonClicked()

    spacing: Kirigami.Units.largeSpacing

    PlasmaComponents3.Label {
        Layout.fillWidth: true
        text: header.title
        textFormat: Text.PlainText
        font.weight: Font.DemiBold
        elide: Text.ElideRight
        Accessible.role: Accessible.Heading
    }
    PillButton {
        id: button
        visible: header.buttonText !== ""
        text: header.buttonText
        iconName: header.buttonIcon
        iconFirst: header.buttonIconFirst
        onClicked: header.buttonClicked()
    }
}
