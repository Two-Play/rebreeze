/*
    A symbol in the tool bar: a ToolButton with its name as tool tip (and
    the key that does the same).

    BarButton { icon.name: "zoom-in"; text: i18n("Zoom in"); shortcut: "Ctrl++"; onClicked: … }

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import QtQuick.Controls as QQC2
import org.kde.kirigami as Kirigami

QQC2.ToolButton {
    id: button
    property string shortcut
    display: QQC2.AbstractButton.IconOnly
    focusPolicy: Qt.TabFocus
    QQC2.ToolTip.text: shortcut === "" ? text : i18nc("tool tip: action (key)", "%1 (%2)", text, shortcut)
    QQC2.ToolTip.visible: hovered
    QQC2.ToolTip.delay: Kirigami.Units.toolTipDelay
    Accessible.name: text
}
