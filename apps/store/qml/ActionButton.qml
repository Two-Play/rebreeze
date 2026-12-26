/*
    The main button of an app: Install, or Open and Remove when it is
    there, or the progress while something is being done.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import ReBreeze.Ui
import ReBreeze.Store

RowLayout {
    id: action

    property string appId
    property bool installed: false
    // which way to get it (index into the app's offers)
    property int offer: 0
    // the job of this app, if one is queued or running
    readonly property var job: {
        for (const j of Store.jobs) if (j.appId === appId) return j;
        return null;
    }
    signal removeRequested()

    spacing: Kirigami.Units.smallSpacing * 2

    ColumnLayout {
        visible: action.job !== null
        spacing: 3
        Layout.preferredWidth: Kirigami.Units.gridUnit * 10
        QQC2.Label {
            text: action.job ? action.job.status + (action.job.progress >= 0 ? "  " + i18nc("percent", "%1 %", action.job.progress) : "") : ""
            color: Style.subText
            font: Kirigami.Theme.smallFont
            elide: Text.ElideRight
            Layout.fillWidth: true
        }
        UsageBar {
            value: action.job && action.job.progress >= 0 ? action.job.progress / 100 : 0
            indeterminate: !action.job || action.job.progress < 0
            warnAt: 2
            duration: Style.animDuration * 2
        }
    }
    QQC2.ToolButton {
        objectName: "cancel"
        visible: action.job !== null
        icon.name: "process-stop"
        display: QQC2.AbstractButton.IconOnly
        QQC2.ToolTip.text: i18n("Cancel")
        QQC2.ToolTip.visible: hovered
        Accessible.name: i18n("Cancel")
        onClicked: Store.cancel(action.appId)
    }
    AccentButton {
        objectName: "install"
        visible: action.job === null && !action.installed
        text: i18n("Install")
        icon.name: "download"
        onClicked: Store.install(action.appId, action.offer)
    }
    AccentButton {
        objectName: "open"
        visible: action.job === null && action.installed
        text: i18n("Open")
        icon.name: "media-playback-start"
        onClicked: Store.launch(action.appId)
    }
    QQC2.Button {
        objectName: "remove"
        visible: action.job === null && action.installed
        text: i18n("Remove")
        icon.name: "edit-delete"
        onClicked: action.removeRequested()
    }
}
