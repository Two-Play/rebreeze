/*
    Updates: apps (Flatpaks) are updated right away, the system's packages
    are downloaded and installed at the next restart, so nothing changes
    under running programs.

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

    Component.onCompleted: if (!Store.updatesChecked && !Store.checkingUpdates) Store.checkUpdates()

    PageTitle {
        title: i18n("Updates")
        subtitle: Store.checkingUpdates ? i18n("Looking for updates…")
            : Store.updates.length > 0 ? i18np("%1 update available", "%1 updates available", Store.updates.length)
            : Store.updatesChecked ? i18n("Everything is up to date") : ""
        QQC2.Button {
            text: i18n("Check again")
            icon.name: "view-refresh"
            enabled: !Store.checkingUpdates && !page.updating
            onClicked: Store.checkUpdates()
        }
        QQC2.Button {
            objectName: "updateAll"
            text: i18n("Update all")
            icon.name: "update-none"
            highlighted: true
            enabled: Store.updates.length > 0 && !Store.checkingUpdates && !page.updating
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
            QQC2.Button {
                text: i18n("Restart now")
                highlighted: true
                onClicked: Store.restart()
            }
        }
    }

    // looking
    QQC2.BusyIndicator {
        visible: Store.checkingUpdates
        running: visible
        Layout.alignment: Qt.AlignHCenter
        Layout.topMargin: Kirigami.Units.gridUnit * 2
    }
    // nothing to do
    ColumnLayout {
        visible: Store.updatesChecked && !Store.checkingUpdates && Store.updates.length === 0 && !Store.restartPending
        spacing: Kirigami.Units.largeSpacing
        Layout.fillWidth: true
        Layout.topMargin: Kirigami.Units.gridUnit * 3
        Kirigami.Icon {
            source: "checkmark"
            isMask: true
            color: Style.positive
            Layout.alignment: Qt.AlignHCenter
            Layout.preferredWidth: Kirigami.Units.iconSizes.huge
            Layout.preferredHeight: Kirigami.Units.iconSizes.huge
        }
        QQC2.Label {
            text: i18n("All apps and the system are up to date.")
            color: Style.subText
            Layout.alignment: Qt.AlignHCenter
        }
    }

    SectionLabel {
        visible: page.apps.length > 0 && !Store.checkingUpdates
        text: i18n("Apps")
    }
    Repeater {
        model: Store.checkingUpdates ? [] : page.apps
        delegate: AppRow {
            required property var modelData
            iconSource: modelData.icon
            title: modelData.name
            subtitle: modelData.detail
            onClicked: if (Store.app(modelData.id).id) page.openApp(modelData.id)
            QQC2.Label {
                text: modelData.version
                color: Style.subText
            }
        }
    }

    SectionLabel {
        visible: page.packages.length > 0 && !Store.checkingUpdates
        text: i18n("System")
    }
    ExpanderCard {
        visible: page.packages.length > 0 && !Store.checkingUpdates
        iconName: "package-x-generic"
        title: i18np("%1 system package", "%1 system packages", page.packages.length)
        subtitle: i18n("Installed at the next restart")
        Repeater {
            model: page.expandedPackages ? page.packages : []
            delegate: SettingCard {
                required property var modelData
                title: modelData.id
                subtitle: modelData.detail
                chevron: false
                QQC2.Label {
                    text: modelData.version
                    color: Style.subText
                    font: Kirigami.Theme.smallFont
                }
            }
        }
    }
    // the list of packages is only built once it is opened
    readonly property bool expandedPackages: true
    Item { implicitHeight: Kirigami.Units.gridUnit * 2 }
}
