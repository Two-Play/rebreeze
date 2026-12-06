/*
    Own page "Feedback": everything of the KDE module "User Feedback"
    (kcm_feedback). How much anonymous usage information Plasma may send
    to KDE (PlasmaUserFeedback), what exactly each program sends at that
    level (they describe it themselves with --feedback, as the module
    asks them) and the data sent so far.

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
        { value: 0, text: i18n("Send nothing"), subtitle: i18n("No information leaves this computer.") },
        { value: 16, text: i18n("Basic system information"), subtitle: i18n("Plasma version, the system and the screen sizes.") },
        { value: 32, text: i18n("Basic usage"), subtitle: i18n("Like above, and how often and how long Plasma is used.") },
        { value: 48, text: i18n("Detailed system information"), subtitle: i18n("Like above, and the graphics, the screens and the hardware.") },
        { value: 64, text: i18n("Detailed usage"), subtitle: i18n("Like above, and which features of Plasma are used.") }
    ]
    readonly property var programNames: ({ "plasmashell": i18n("Plasma desktop"), "plasma-discover": i18n("Discover") })
    // what the programs send at the chosen level: [{program, items}]
    readonly property var sent: {
        const out = [];
        for (const s of PrivTools.feedbackSources) {
            if (s.mode > level) continue;
            let entry = out.find(e => e.program === s.program);
            if (!entry) { entry = { program: s.program, items: [] }; out.push(entry); }
            entry.items.push(s.description);
        }
        return out;
    }
    Component.onCompleted: PrivTools.loadFeedbackSources()

    QQC2.Label {
        text: i18n("Anonymous information helps KDE improve Plasma. It never contains your files, the websites you visit, names or what you type.")
        color: Style.subText
        wrapMode: Text.Wrap
        Layout.fillWidth: true
        Layout.leftMargin: Kirigami.Units.smallSpacing
        Layout.bottomMargin: Kirigami.Units.smallSpacing
    }
    RadioCard {
        iconName: "cloud-upload"
        title: i18n("What Plasma may send")
        model: page.levels
        value: page.level
        onActivated: v => Sys.write("PlasmaUserFeedback", "Global", "FeedbackLevel", v)
    }

    SectionLabel { visible: page.level > 0; text: i18n("What is sent") }
    QQC2.Label {
        visible: page.level > 0 && page.sent.length === 0
        text: i18n("Asking the programs what they send…")
        color: Style.subText
        Layout.leftMargin: Kirigami.Units.smallSpacing
    }
    Repeater {
        model: page.level > 0 ? page.sent : []
        delegate: Card {
            required property var modelData
            spacing: Kirigami.Units.smallSpacing
            QQC2.Label {
                text: page.programNames[modelData.program] || modelData.program
                font.weight: Font.DemiBold
                color: Style.text
            }
            Repeater {
                model: modelData.items
                delegate: QQC2.Label {
                    required property string modelData
                    text: "·  " + modelData
                    color: Style.subText
                    wrapMode: Text.Wrap
                    Layout.fillWidth: true
                }
            }
        }
    }

    SectionLabel { text: i18n("More") }
    Repeater {
        model: PrivTools.feedbackAudits
        delegate: SettingCard {
            required property var modelData
            iconName: "folder-open"
            title: i18n("Data sent by %1", page.programNames[modelData.program] || modelData.program)
            subtitle: i18n("Every report that left this computer")
            onClicked: Qt.openUrlExternally("file://" + modelData.path)
        }
    }
    SettingCard {
        iconName: "internet-services"
        title: i18n("Privacy policy of KDE")
        subtitle: "kde.org/privacypolicy-apps"
        onClicked: Qt.openUrlExternally("https://kde.org/privacypolicy-apps.php")
    }
}
