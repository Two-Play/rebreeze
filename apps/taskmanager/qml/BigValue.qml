/*
    The big number at the top right of a detail view; it glides to every
    new value. format: value → text (a percentage unless set).

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import QtQuick.Controls as QQC2
import ReBreeze.TaskManager
import ReBreeze.Ui

QQC2.Label {
    property real value
    property var format: v => i18nc("percent", "%1 %", Math.round(v))
    property real shown: value
    Behavior on shown { NumberAnimation { duration: System.interval * 0.8; easing.type: Easing.InOutCubic } }
    text: format(shown)
    font.pointSize: Style.titleSize
    font.weight: Font.DemiBold
    font.features: { "tnum": 1 }
}
