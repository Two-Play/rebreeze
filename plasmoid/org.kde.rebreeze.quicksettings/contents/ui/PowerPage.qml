/*
    Power: the power modes (power-profiles-daemon), and below them the switch
    that keeps the computer awake ("block sleep and screen locking", as in
    KDE's battery applet) with the apps that block sleep right now.
    SPDX-License-Identifier: LGPL-2.1-or-later
*/
import QtQuick
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import org.kde.plasma.components as PlasmaComponents3

DetailPage {
    id: page

    readonly property var power: root.power
    readonly property var names: ({
        "power-saver": [i18n("Power saver"), i18n("Longer battery life, less performance"), "battery-profile-powersave"],
        "balanced": [i18n("Balanced"), i18n("Performance and energy in balance"), "battery-profile-balanced"],
        "performance": [i18n("Best performance"), i18n("Uses more energy"), "battery-profile-performance"]
    })

    title: i18n("Power")
    settingsText: i18n("More power settings")
    onSettingsRequested: root.openSettings("kcm_powerdevilprofilesconfig")
    model: power && power.hasProfiles ? power.profiles : null

    delegate: ListRow {
        required property string modelData
        readonly property var info: page.names[modelData] || [modelData, "", "speedometer"]
        iconName: info[2]
        title: info[0]
        subtitle: info[1]
        current: page.power.profile === modelData
        onClicked: page.power.setProfile(modelData)
    }

    listFooter: ColumnLayout {
        id: sleepPart
        objectName: "sleepPart"
        width: ListView.view ? ListView.view.width : implicitWidth
        visible: page.power !== null && page.power.canBlockSleep === true
        spacing: 2

        readonly property bool blocked: visible && page.power.sleepBlocked
        readonly property var blockers: visible ? page.power.blockers : []

        PlasmaComponents3.Label {
            Layout.fillWidth: true
            Layout.topMargin: Kirigami.Units.largeSpacing
            Layout.leftMargin: Kirigami.Units.largeSpacing
            Layout.bottomMargin: Kirigami.Units.smallSpacing
            text: i18n("Sleep and screen locking")
            font: Kirigami.Theme.smallFont
            opacity: 0.7
        }
        ListRow {
            id: blockRow
            objectName: "blockSleep"
            Layout.fillWidth: true
            iconName: sleepPart.blocked ? "system-suspend-inhibited" : "system-suspend-uninhibited"
            title: i18n("Block sleep and screen locking")
            subtitle: page.power && page.power.sleepBlockFailed ? i18n("Could not be changed")
                    : sleepPart.blocked ? i18n("On: the computer stays awake until you turn this off")
                                        : i18n("Off: the computer sleeps and locks as set up")
            current: sleepPart.blocked
            onClicked: page.power.setSleepBlocked(!sleepPart.blocked)
            Accessible.role: Accessible.CheckBox
            Accessible.checked: sleepPart.blocked
            trailing: PlasmaComponents3.Switch {
                objectName: "blockSleepSwitch"
                checked: sleepPart.blocked
                // the row is the control (one focus stop); the switch shows the state
                focusPolicy: Qt.NoFocus
                Accessible.ignored: true
                onToggled: {
                    page.power.setSleepBlocked(checked);
                    // follows the system, not the click
                    checked = Qt.binding(() => sleepPart.blocked);
                }
            }
        }

        PlasmaComponents3.Label {
            Layout.fillWidth: true
            Layout.topMargin: Kirigami.Units.largeSpacing
            Layout.leftMargin: Kirigami.Units.largeSpacing
            Layout.bottomMargin: Kirigami.Units.smallSpacing
            visible: sleepPart.blockers.length > 0
            text: i18np("An app is blocking sleep or screen locking", "%1 apps are blocking sleep or screen locking", sleepPart.blockers.length)
            font: Kirigami.Theme.smallFont
            opacity: 0.7
        }
        Repeater {
            model: sleepPart.blockers
            ListRow {
                id: blocker
                required property var modelData
                objectName: "blocker-" + modelData.appName
                Layout.fillWidth: true
                interactive: false
                iconName: modelData.icon !== "" ? modelData.icon : "application-x-executable"
                title: modelData.name
                subtitle: modelData.allowed === false ? i18n("Ignored: %1", modelData.reason || i18n("no reason given"))
                                                      : (modelData.reason || i18n("No reason given"))
                opacity: modelData.allowed === false ? 0.6 : 1
                trailing: PlasmaComponents3.ToolButton {
                    text: blocker.modelData.allowed === false ? i18n("Allow") : i18n("Ignore")
                    Accessible.name: blocker.modelData.allowed === false
                        ? i18n("Let %1 block sleep again", blocker.modelData.name)
                        : i18n("Ignore that %1 blocks sleep", blocker.modelData.name)
                    PlasmaComponents3.ToolTip.text: Accessible.name
                    PlasmaComponents3.ToolTip.visible: hovered
                    onClicked: page.power.setBlockerAllowed(blocker.modelData.appName, blocker.modelData.reason,
                                                            blocker.modelData.allowed === false)
                }
            }
        }
    }
}
