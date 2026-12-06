/*
    Shown on every page while the memory is fuller than the warning limit.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import ReBreeze.TaskManager
import ReBreeze.Ui

Notice {
    id: banner

    property bool showButton: true
    signal memoryHogs()

    readonly property bool active: System.warnEnabled && System.memPercent >= System.warnThreshold

    visible: active
    type: "error"
    title: i18n("Memory almost full (%1 %)", Math.round(System.memPercent))
    text: i18n("%1 of %2 in use. Close apps you do not need, or the computer may become slow.",
               System.formatBytes(System.memUsed), System.formatBytes(System.memTotal))
    actionText: showButton ? i18n("Show biggest apps") : ""
    onAction: memoryHogs()
    Layout.bottomMargin: Kirigami.Units.largeSpacing
}
