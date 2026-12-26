/*
    A symbol in the header: a flat button with its name as tool tip (and
    the key that does the same). It never takes the keyboard, so the
    arrow keys and Space keep going to the preview.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import QtQuick.Controls as QQC2
import org.kde.kirigami as Kirigami

QQC2.ToolButton {
    property string shortcut
    display: QQC2.AbstractButton.IconOnly
    focusPolicy: Qt.NoFocus
    QQC2.ToolTip.text: shortcut === "" ? text : i18nc("tool tip: action (key)", "%1 (%2)", text, shortcut)
    QQC2.ToolTip.visible: hovered
    QQC2.ToolTip.delay: Kirigami.Units.toolTipDelay
    Accessible.name: text
}
