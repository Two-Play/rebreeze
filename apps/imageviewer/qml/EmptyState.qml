/*
    No picture yet (or the folder became empty): a large symbol, a line of
    text and the one button that matters, Open.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import ReBreeze.Ui
import ReBreeze.Ui.Native

ColumnLayout {
    id: empty
    property string message
    signal openRequested()
    spacing: Kirigami.Units.largeSpacing

    Kirigami.Icon {
        // single-coloured where the theme has such a form, tinted only then
        source: Icons.symbolic("image-x-generic")
        isMask: Icons.monochrome(source)
        color: Style.subText
        Layout.preferredWidth: Kirigami.Units.iconSizes.enormous
        Layout.preferredHeight: Kirigami.Units.iconSizes.enormous
        Layout.alignment: Qt.AlignHCenter
    }
    Kirigami.Heading {
        text: i18n("No picture open")
        level: 2
        Layout.alignment: Qt.AlignHCenter
    }
    QQC2.Label {
        text: empty.message !== "" ? empty.message : i18n("Open a picture, or drop one here.")
        color: Style.subText
        wrapMode: Text.Wrap
        horizontalAlignment: Text.AlignHCenter
        Layout.maximumWidth: Kirigami.Units.gridUnit * 24
        Layout.alignment: Qt.AlignHCenter
    }
    AccentButton {
        objectName: "openButton"
        text: i18n("Open a picture")
        icon.name: "document-open"
        Layout.alignment: Qt.AlignHCenter
        Layout.topMargin: Kirigami.Units.largeSpacing
        onClicked: empty.openRequested()
    }
}
