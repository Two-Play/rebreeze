/*
    Title above a group of cards.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami

QQC2.Label {
    textFormat: Text.PlainText
    property bool first: false
    font.weight: Font.DemiBold
    Layout.topMargin: first ? 0 : Kirigami.Units.gridUnit
    Layout.bottomMargin: Kirigami.Units.smallSpacing
}
