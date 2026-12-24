/*
    Updates: apps (Flatpaks) are updated right away, the system's packages
    right away or at the next restart, as the settings say (or as asked
    each time). Each update shows what it needs afterwards (a restart of
    the computer, logging out, restarting an open app, or nothing), the
    page what all of them need, and after installing it offers just that.
    Each update can be done on its own or all at once; a click on one shows
    what the source tells about it.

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

    // runtimes and other parts of Flatpak that apps need: a group of their own
    readonly property var components: Store.updates.filter(u => u.kind === "flatpak" && u.component === true)
    readonly property var apps: Store.updates.filter(u => (u.kind === "flatpak" && u.component !== true) || (u.kind !== "flatpak" && u.icon !== "package-x-generic"))
    readonly property var packages: Store.updates.filter(u => u.kind === "package" && u.icon === "package-x-generic")
    readonly property bool updating: Store.jobs.some(j => j.action === "update")
    // updates that are neither done nor on their way
    readonly property bool todo: Store.updates.some(u => !(Store.updateResults[u.key] || {}).ok
                                                        && !Store.jobs.some(j => (j.keys || []).indexOf(u.key) >= 0))
    // "Update all" waits in the queue or runs
    readonly property bool updatingAll: Store.jobs.some(j => j.action === "update" && j.appId === "")
    // system packages still to do: with "ask", the page asks when
    readonly property bool packagesToDo: page.packages.some(u => !(Store.updateResults[u.key] || {}).ok)
    readonly property bool asks: Store.applyMode === "ask" && page.packagesToDo
    readonly property var summary: Store.restartSummary
    readonly property string summaryText: summary.level === "system" ? i18n("Restart required")
        : summary.level === "session" ? i18n("Log out required")
        : summary.level === "app" ? i18np("Restart app %2", "Restart apps %2", summary.apps.length, summary.apps.join(", "))
        : i18n("No restart needed")
    function dateText(d) { return Qt.formatDate(d, Qt.locale().dateFormat(Locale.LongFormat)); }

    Component.onCompleted: if (!Store.updatesChecked && !Store.checkingUpdates) Store.checkUpdates()

    // looking, or nothing to do: in the middle of what is visible, not part
    // of the scrolling column (so it never ends up below the window)
    readonly property bool upToDate: Store.updatesChecked && !Store.checkingUpdates && !Store.updatesFailed && Store.updates.length === 0 && !Store.restartPending
    // the check could not ask PackageKit or flatpak and found nothing:
    // that is no "up to date"
    readonly property bool checkFailed: Store.updatesChecked && !Store.checkingUpdates && Store.updatesFailed && Store.updates.length === 0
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
        ColumnLayout {
            objectName: "checkFailed"
            anchors.centerIn: parent
            visible: page.checkFailed
            spacing: Kirigami.Units.largeSpacing
            Kirigami.Icon {
                Layout.alignment: Qt.AlignHCenter
                source: "dialog-warning"
                implicitWidth: Kirigami.Units.iconSizes.huge
                implicitHeight: implicitWidth
            }
            QQC2.Label {
                text: i18n("Could not check for updates")
                font.pointSize: Kirigami.Theme.defaultFont.pointSize * 1.3
                font.weight: Font.DemiBold
                Layout.alignment: Qt.AlignHCenter
            }
            QQC2.Label {
                text: i18n("PackageKit or Flatpak did not answer, or there is no network connection.")
                textFormat: Text.PlainText
                color: Style.subText
                horizontalAlignment: Text.AlignHCenter
                Layout.alignment: Qt.AlignHCenter
            }
            QQC2.Button {
                text: i18n("Try again")
                icon.name: "view-refresh"
                Layout.alignment: Qt.AlignHCenter
                onClicked: Store.refreshAndCheckUpdates()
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
            onClicked: Store.refreshAndCheckUpdates()
        }
        AccentButton {
            id: updateAll
            objectName: "updateAll"
            text: i18n("Update all")
            icon.name: "update-none"
            enabled: page.todo && !Store.checkingUpdates && !page.updatingAll
            onClicked: page.asks ? whenMenu.popup(updateAll, 0, updateAll.height) : Store.updateAll()
            WhenMenu {
                id: whenMenu
                objectName: "updateAllWhen"
                onChosen: mode => Store.updateAll(mode)
            }
        }
        // "Update all" can be stopped: the part that runs is asked to end, the rest is not started
        QQC2.Button {
            objectName: "cancelUpdateAll"
            visible: page.updatingAll
            text: i18n("Cancel")
            icon.name: "dialog-cancel"
            onClicked: Store.cancel("")
        }
    }

    // what the updates still to do need once they are installed
    RowLayout {
        objectName: "restartSummary"
        visible: Store.pendingUpdates > 0 && !Store.checkingUpdates
        spacing: Kirigami.Units.smallSpacing
        Layout.leftMargin: Kirigami.Units.smallSpacing
        Kirigami.Icon {
            source: page.summary.level === "system" ? "system-reboot-symbolic"
                  : page.summary.level === "session" ? "system-log-out-symbolic"
                  : page.summary.level === "app" ? "view-refresh-symbolic" : "checkmark"
            isMask: true
            color: page.summary.level === "none" ? Style.positive : Style.subText
            Layout.preferredWidth: Kirigami.Units.iconSizes.small
            Layout.preferredHeight: Kirigami.Units.iconSizes.small
        }
        QQC2.Label {
            objectName: "restartSummaryText"
            text: page.summaryText
            color: Style.subText
            elide: Text.ElideRight
            Layout.fillWidth: true
        }
    }

    Notice {
        objectName: "pausedNotice"
        visible: Store.paused
        type: "info"
        text: i18n("Automatic updates are paused until %1. You can still update here.", page.dateText(Store.pausedUntil))
    }

    // after installing: just what the updates need, nothing more
    component RestartCard: Card {
        id: rc
        property string iconName
        property string title
        property string text
        property string actionText
        property string actionIcon
        signal action()
        color: Qt.tint(Style.card, Style.alpha(Style.accent, 0.12))
        border.color: Style.alpha(Style.accent, 0.4)
        RowLayout {
            spacing: Kirigami.Units.largeSpacing
            Layout.fillWidth: true
            Kirigami.Icon {
                source: rc.iconName
                Layout.preferredWidth: Kirigami.Units.iconSizes.medium
                Layout.preferredHeight: Kirigami.Units.iconSizes.medium
            }
            ColumnLayout {
                spacing: 1
                Layout.fillWidth: true
                QQC2.Label {
                    text: rc.title
                    font.weight: Font.DemiBold
                    wrapMode: Text.Wrap
                    Layout.fillWidth: true
                }
                QQC2.Label {
                    text: rc.text
                    color: Style.subText
                    wrapMode: Text.Wrap
                    Layout.fillWidth: true
                }
            }
            QQC2.Button {
                objectName: "later"
                text: i18n("Later")
                onClicked: Store.dismissRestart()
            }
            AccentButton {
                objectName: "restartAction"
                text: rc.actionText
                icon.name: rc.actionIcon
                onClicked: rc.action()
            }
        }
    }

    // updates are waiting for the restart (offline), or installed ones need it
    RestartCard {
        objectName: "restartCard"
        visible: (Store.restartPending || Store.restartNeeded === "system") && !Store.restartDismissed
        iconName: "system-reboot"
        title: i18n("Restart to finish the updates")
        text: Store.restartPending ? i18n("The system updates are downloaded and are installed while the computer restarts.")
                                   : i18n("Some of the installed updates are only used after the computer restarts.")
        actionText: i18n("Restart now")
        actionIcon: "system-reboot"
        onAction: Store.restart()
    }
    RestartCard {
        objectName: "logoutCard"
        visible: Store.restartNeeded === "session" && !Store.restartPending && !Store.restartDismissed
        iconName: "system-log-out"
        title: i18n("Log out to finish the updates")
        text: i18n("Parts of the desktop were updated. They are used after you log out and in again.")
        actionText: i18n("Log out")
        actionIcon: "system-log-out"
        onAction: Store.logout()
    }
    // open apps that were updated
    Card {
        objectName: "restartAppsCard"
        visible: Store.restartApps.length > 0
        ColumnLayout {
            spacing: Kirigami.Units.smallSpacing
            Layout.fillWidth: true
            QQC2.Label {
                text: i18np("An open app was updated", "Open apps were updated", Store.restartApps.length)
                font.weight: Font.DemiBold
            }
            QQC2.Label {
                text: i18n("They use the new version after they start again. Save your work in them first.")
                color: Style.subText
                wrapMode: Text.Wrap
                Layout.fillWidth: true
            }
            Repeater {
                model: Store.restartApps
                delegate: RowLayout {
                    required property var modelData
                    spacing: Kirigami.Units.largeSpacing
                    Layout.fillWidth: true
                    Kirigami.Icon {
                        source: modelData.icon || "application-x-executable"
                        fallback: "application-x-executable"
                        Layout.preferredWidth: Kirigami.Units.iconSizes.smallMedium
                        Layout.preferredHeight: Kirigami.Units.iconSizes.smallMedium
                    }
                    QQC2.Label {
                        text: modelData.name
                        elide: Text.ElideRight
                        Layout.fillWidth: true
                    }
                    QQC2.Button {
                        objectName: "restartApp:" + modelData.id
                        text: i18n("Restart app")
                        icon.name: "view-refresh"
                        Accessible.name: i18n("Restart %1", modelData.name)
                        onClicked: Store.restartApp(modelData.key)
                    }
                }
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
        objectName: "componentsHeading"
        visible: page.components.length > 0 && !Store.checkingUpdates
        text: i18n("System components")
    }
    Repeater {
        model: Store.checkingUpdates ? [] : page.components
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
        subtitle: Store.applyMode === "now" ? i18n("Installed right away")
                : Store.applyMode === "ask" ? i18n("You choose when they are installed")
                : i18n("Installed at the next restart")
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
