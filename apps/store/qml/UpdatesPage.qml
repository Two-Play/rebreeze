/*
    Updates: apps (Flatpaks) are updated right away, the system's packages
    are downloaded and installed at the next restart, so nothing changes
    under running programs. Each update can be done on its own or all at
    once; a click on one shows what the source tells about it.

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

    readonly property var apps: Store.updates.filter(u => u.kind === "flatpak" || u.icon !== "package-x-generic")
    readonly property var packages: Store.updates.filter(u => u.kind === "package" && u.icon === "package-x-generic")
    readonly property bool updating: Store.jobs.some(j => j.action === "update")
    // updates that are neither done nor on their way
    readonly property bool todo: Store.updates.some(u => !(Store.updateResults[u.key] || {}).ok
                                                        && !Store.jobs.some(j => (j.keys || []).indexOf(u.key) >= 0))
    // "Update all" waits in the queue or runs
    readonly property bool updatingAll: Store.jobs.some(j => j.action === "update" && j.appId === "")

    Component.onCompleted: if (!Store.updatesChecked && !Store.checkingUpdates) Store.checkUpdates()

    // looking, or nothing to do: in the middle of what is visible, not part
    // of the scrolling column (so it never ends up below the window)
    readonly property bool upToDate: Store.updatesChecked && !Store.checkingUpdates && Store.updates.length === 0 && !Store.restartPending
    background: Item {
        objectName: "emptyState"
        QQC2.BusyIndicator {
            anchors.centerIn: parent
            visible: Store.checkingUpdates
            running: visible
        }
        ColumnLayout {
            id: done
            anchors.centerIn: parent
            visible: opacity > 0
            opacity: page.upToDate ? 1 : 0
            scale: page.upToDate ? 1 : 0.92
            Behavior on opacity { NumberAnimation { duration: Style.animDuration * 1.5; easing.type: Easing.OutCubic } }
            Behavior on scale { NumberAnimation { duration: Style.animDuration * 1.5; easing.type: Easing.OutBack } }
            spacing: Kirigami.Units.largeSpacing
            Rectangle {
                Layout.alignment: Qt.AlignHCenter
                Layout.preferredWidth: Kirigami.Units.iconSizes.huge * 1.6
                Layout.preferredHeight: width
                radius: width / 2
                color: Style.alpha(Style.positive, 0.14)
                Kirigami.Icon {
                    anchors.centerIn: parent
                    source: "checkmark"
                    isMask: true
                    color: Style.positive
                    width: Kirigami.Units.iconSizes.large
                    height: width
                }
            }
            QQC2.Label {
                text: i18n("Everything is up to date")
                font.pointSize: Kirigami.Theme.defaultFont.pointSize * 1.3
                font.weight: Font.DemiBold
                horizontalAlignment: Text.AlignHCenter
                Layout.alignment: Qt.AlignHCenter
            }
            QQC2.Label {
                text: i18n("All apps and the system are up to date.")
                color: Style.subText
                horizontalAlignment: Text.AlignHCenter
                Layout.alignment: Qt.AlignHCenter
            }
        }
    }

    PageTitle {
        title: i18n("Updates")
        subtitle: Store.checkingUpdates ? i18n("Looking for updates…")
            : Store.pendingUpdates > 0 ? i18np("%1 update available", "%1 updates available", Store.pendingUpdates)
            : Store.updates.length > 0 ? i18n("All updates are done")
            : ""
        QQC2.Button {
            text: i18n("Check again")
            icon.name: "view-refresh"
            enabled: !Store.checkingUpdates && !page.updating
            onClicked: Store.checkUpdates()
        }
        AccentButton {
            objectName: "updateAll"
            text: i18n("Update all")
            icon.name: "update-none"
            enabled: page.todo && !Store.checkingUpdates && !page.updatingAll
            onClicked: Store.updateAll()
        }
    }

    // updates are waiting for the restart
    Card {
        visible: Store.restartPending
        color: Qt.tint(Style.card, Style.alpha(Style.accent, 0.12))
        border.color: Style.alpha(Style.accent, 0.4)
        RowLayout {
            spacing: Kirigami.Units.largeSpacing
            Layout.fillWidth: true
            Kirigami.Icon {
                source: "system-reboot"
                Layout.preferredWidth: Kirigami.Units.iconSizes.medium
                Layout.preferredHeight: Kirigami.Units.iconSizes.medium
            }
            ColumnLayout {
                spacing: 1
                Layout.fillWidth: true
                QQC2.Label {
                    text: i18n("Restart to finish the updates")
                    font.weight: Font.DemiBold
                }
                QQC2.Label {
                    text: i18n("The system updates are downloaded and are installed while the computer restarts.")
                    color: Style.subText
                    wrapMode: Text.Wrap
                    Layout.fillWidth: true
                }
            }
            AccentButton {
                text: i18n("Restart now")
                icon.name: "system-reboot"
                onClicked: Store.restart()
            }
        }
    }

    SectionLabel {
        visible: page.apps.length > 0 && !Store.checkingUpdates
        text: i18n("Apps")
    }
    Repeater {
        model: Store.checkingUpdates ? [] : page.apps
        delegate: UpdateRow {
            required property var modelData
            objectName: "updateRow:" + modelData.id
            entry: modelData
            onOpenApp: id => page.openApp(id)
        }
    }

    SectionLabel {
        visible: page.packages.length > 0 && !Store.checkingUpdates
        text: i18n("System")
    }
    ExpanderCard {
        objectName: "systemPackages"
        visible: page.packages.length > 0 && !Store.checkingUpdates
        iconName: "package-x-generic"
        title: i18np("%1 system package", "%1 system packages", page.packages.length)
        subtitle: i18n("Installed at the next restart")
        Repeater {
            model: Store.checkingUpdates ? [] : page.packages
            delegate: UpdateRow {
                required property var modelData
                objectName: "updateRow:" + modelData.id
                entry: modelData
                onOpenApp: id => page.openApp(id)
            }
        }
    }
    Item { implicitHeight: Kirigami.Units.gridUnit * 2 }
}
