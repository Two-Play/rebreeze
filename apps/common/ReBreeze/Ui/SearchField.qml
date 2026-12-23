/*
    Search field with the magnifier drawn in the text colour, so it shows
    on light and dark schemes alike. Escape clears it.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami

QQC2.TextField {
    id: field

    leftPadding: Kirigami.Units.gridUnit * 1.8
    Accessible.name: placeholderText
    // Escape clears; with nothing to clear it goes on (closes the dialog)
    Keys.onEscapePressed: event => {
        if (text === "") event.accepted = false;
        else text = "";
    }

    Kirigami.Icon {
        anchors.left: parent.left
        anchors.leftMargin: Kirigami.Units.smallSpacing * 2
        anchors.verticalCenter: parent.verticalCenter
        width: Kirigami.Units.iconSizes.small
        height: width
        source: "search"
        isMask: true
        color: Style.subText
    }
}
