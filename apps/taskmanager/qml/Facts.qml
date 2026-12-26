/*
    The changing values under the graphs (Fact items), in two or three
    columns.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import QtQuick.Layouts
import org.kde.kirigami as Kirigami

GridLayout {
    Layout.fillWidth: true
    Layout.topMargin: Kirigami.Units.smallSpacing
    columns: width > Kirigami.Units.gridUnit * 26 ? 3 : 2
    columnSpacing: Kirigami.Units.gridUnit * 2
    rowSpacing: Kirigami.Units.largeSpacing
}
