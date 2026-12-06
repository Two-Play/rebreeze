/*
    The apps on this computer that the store knows, to open or remove.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import ReBreeze.Ui
import ReBreeze.Store

ScrollPage {
    id: page

    signal openApp(string id)
    signal removeRequested(string id)

    AppModel {
        id: apps
        objectName: "installedModel"
        installedOnly: true
        search: filter.text.trim()
    }

    PageTitle {
        title: i18n("Installed")
        subtitle: i18np("%1 app on this computer", "%1 apps on this computer", Store.installedCount)
        SearchField {
            id: filter
            placeholderText: i18n("Filter")
            Layout.preferredWidth: Kirigami.Units.gridUnit * 12
        }
    }

    Repeater {
        model: apps
        delegate: AppRow {
            id: row
            required property var model
            iconSource: model.iconSource
            title: model.name
            subtitle: model.installedSource + (model.summary ? " · " + model.summary : "")
            onClicked: page.openApp(model.appId)

            ColumnLayout {
                visible: row.model.busy
                Layout.preferredWidth: Kirigami.Units.gridUnit * 6
                UsageBar {
                    value: row.model.progress >= 0 ? row.model.progress / 100 : 0
                    warnAt: 2
                }
            }
            QQC2.Button {
                visible: !row.model.busy
                text: i18n("Open")
                onClicked: Store.launch(row.model.appId)
            }
            QQC2.ToolButton {
                visible: !row.model.busy
                icon.name: "edit-delete"
                onClicked: page.removeRequested(row.model.appId)
                Accessible.name: i18n("Remove")
                QQC2.ToolTip.text: i18n("Remove")
                QQC2.ToolTip.visible: hovered
                QQC2.ToolTip.delay: Kirigami.Units.toolTipDelay
            }
        }
    }
    QQC2.Label {
        visible: apps.count === 0
        text: filter.text !== "" ? i18n("No installed app matches.") : i18n("No apps from the store are installed.")
        color: Style.subText
        Layout.alignment: Qt.AlignHCenter
        Layout.topMargin: Kirigami.Units.gridUnit * 2
    }
    Item { implicitHeight: Kirigami.Units.gridUnit * 2 }
}
