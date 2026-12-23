/*
    Before anything happens: every step that will run, in order, with the
    command behind it – and what to expect (Plasma restarting, signing
    out once at the end).

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import ReBreeze.Installer
import ReBreeze.Ui

ScrollPage {
    id: page
    objectName: "summaryPage"
    // recomputed when a choice on this page changes
    readonly property var steps: { win.removeApps; return win.plan(); }
    readonly property var installedApps: win.appCatalog.filter(a => win.installedApp(a.id))

    PageTitle {
        title: win.mode === "remove" ? i18n("Remove ReBreeze") : i18n("Ready to install")
        subtitle: win.mode === "remove" ? i18n("The settings from before the first installation come back.")
            : i18n("These steps run one after the other. You can watch them and read their output.")
    }

    SwitchCard {
        objectName: "removeAppsCard"
        visible: win.mode === "remove" && page.installedApps.length > 0
        iconName: "edit-delete"
        title: i18n("Also remove the apps")
        subtitle: page.installedApps.map(a => a.name).join(", ")
        isOn: win.removeApps
        onSwitched: on => win.removeApps = on
    }

    SectionLabel { text: i18np("%1 step", "%1 steps", page.steps.length); first: win.mode !== "remove" }
    Card {
        objectName: "stepsCard"
        spacing: Kirigami.Units.largeSpacing
        Repeater {
            model: page.steps
            RowLayout {
                required property var modelData
                required property int index
                spacing: Kirigami.Units.largeSpacing
                Layout.fillWidth: true
                Rectangle {
                    Layout.alignment: Qt.AlignTop
                    implicitWidth: Kirigami.Units.gridUnit * 1.4
                    implicitHeight: implicitWidth
                    radius: width / 2
                    color: Style.accentSoft
                    QQC2.Label {
                        anchors.centerIn: parent
                        text: index + 1
                        font: Kirigami.Theme.smallFont
                    }
                }
                ColumnLayout {
                    spacing: 0
                    Layout.fillWidth: true
                    QQC2.Label { text: modelData.title; Layout.fillWidth: true; wrapMode: Text.Wrap }
                    QQC2.Label {
                        text: "./" + modelData.command.join(" ")
                        font.family: "monospace"
                        font.pointSize: Kirigami.Theme.smallFont.pointSize
                        color: Style.subText
                        Layout.fillWidth: true
                        elide: Text.ElideRight
                    }
                }
            }
        }
    }

    Notice {
        visible: win.mode === "install" && win.replacePanels
        type: "warning"
        text: i18n("All panels are replaced by the new centred panel.")
    }
    Notice {
        visible: win.mode === "install" && win.apps.length > 0
        type: "info"
        text: i18n("%1 apps are built – that can take a while. You can use the computer meanwhile.", win.apps.length)
    }
    Notice {
        type: "info"
        text: i18n("Plasma may restart briefly. At the end, sign out and in again once so that every app shows the new look.")
    }
}
