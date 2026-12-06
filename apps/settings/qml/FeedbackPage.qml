/*
    Own page "Feedback": how much anonymous usage information Plasma may
    send to KDE (PlasmaUserFeedback, like the KDE module).

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import ReBreeze.Settings
import ReBreeze.Ui

OwnPage {
    id: page
    area: "privacy"
    title: i18n("Feedback")

    readonly property int level: { Sys.revision; return Number(Sys.read("PlasmaUserFeedback", "Global", "FeedbackLevel", 0)); }
    readonly property var levels: [
        { value: 0, text: i18n("Send nothing"), detail: i18n("No information leaves this computer.") },
        { value: 16, text: i18n("Basic system information"), detail: i18n("Plasma version, the system and the screen sizes.") },
        { value: 32, text: i18n("Basic usage"), detail: i18n("Like above, and how often and how long Plasma is used.") },
        { value: 48, text: i18n("Detailed system information"), detail: i18n("Like above, and the graphics, the screens and the hardware.") },
        { value: 64, text: i18n("Detailed usage"), detail: i18n("Like above, and which features of Plasma are used.") }
    ]

    QQC2.Label {
        text: i18n("Anonymous information helps KDE improve Plasma. It never contains files, names or what you type.")
        color: Style.subText
        wrapMode: Text.Wrap
        Layout.fillWidth: true
        Layout.leftMargin: Kirigami.Units.smallSpacing
        Layout.bottomMargin: Kirigami.Units.smallSpacing
    }
    QQC2.ButtonGroup { id: group }
    Repeater {
        model: page.levels
        delegate: SettingCard {
            id: row
            required property var modelData
            iconName: modelData.value === 0 ? "security-high" : "cloud-upload"
            title: modelData.text
            subtitle: modelData.detail
            chevron: false
            onClicked: Sys.write("PlasmaUserFeedback", "Global", "FeedbackLevel", modelData.value)
            QQC2.RadioButton {
                QQC2.ButtonGroup.group: group
                checked: row.modelData.value === page.level
                onToggled: Sys.write("PlasmaUserFeedback", "Global", "FeedbackLevel", row.modelData.value)
                Accessible.name: row.title
            }
        }
    }

    SectionLabel { text: i18n("More") }
    SettingCard {
        iconName: "configure"
        title: i18n("All settings")
        subtitle: i18n("What exactly is sent, per app, and the complete KDE module")
        onClicked: page.moduleClicked("kcm_feedback")
    }
}
