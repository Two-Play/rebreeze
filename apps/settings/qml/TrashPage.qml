/*
    Own page "Trash": everything of the KDE module "Trash" (kcm_trash).
    For the trash of each drive: delete files after some days, a size
    limit as a share of the drive and what happens when it is reached
    (warn, delete the oldest or the biggest files). ktrashrc with one
    group per trash folder like in the KDE module; KIO's trash reads it.
    Also emptying the trash and opening it.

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
    title: i18n("Trash")

    readonly property var trashes: PrivTools.trashes
    function get(path, key, fallback) {
        PrivTools.revision;
        return PrivTools.trashRead(path, key, fallback);
    }
    // from the counted sizes; until then what KIO's trash noted last
    readonly property bool empty: {
        PrivTools.revision; Sys.revision;
        if (trashes.length > 0 && trashes.every(t => t.size >= 0)) return trashes.every(t => t.size === 0);
        return Sys.read("trashrc", "Status", "Empty", true) === true;
    }
    Component.onCompleted: PrivTools.loadTrashes()

    SettingCard {
        iconName: page.empty ? "user-trash" : "user-trash-full"
        title: i18n("Trash")
        subtitle: page.empty ? i18n("The trash is empty") : i18n("Deleted files wait here until the trash is emptied")
        chevron: false
        RowLayout {
            spacing: Kirigami.Units.smallSpacing
            QQC2.Button {
                text: i18n("Open")
                icon.name: "folder-open"
                onClicked: Qt.openUrlExternally("trash:/")
            }
            QQC2.Button {
                text: i18n("Empty…")
                icon.name: "trash-empty"
                enabled: !page.empty
                onClicked: emptyDialog.open()
            }
        }
    }

    Repeater {
        model: page.trashes
        delegate: ColumnLayout {
            id: trash
            required property var modelData
            required property int index
            readonly property string path: modelData.path
            readonly property bool useTime: page.get(path, "UseTimeLimit", false) === true
            readonly property bool useSize: page.get(path, "UseSizeLimit", true) === true
            readonly property real percent: Number(page.get(path, "Percent", 10.0))
            spacing: 4
            Layout.fillWidth: true

            SectionLabel {
                first: false
                textFormat: Text.PlainText
                text: trash.modelData.name !== "" ? i18n("Trash on %1", trash.modelData.name) : i18n("Trash of your home folder")
            }
            Card {
                spacing: Kirigami.Units.smallSpacing
                RowLayout {
                    Layout.fillWidth: true
                    QQC2.Label {
                        text: trash.modelData.size < 0 ? i18n("Counting…")
                              : i18n("%1 in the trash", PrivTools.formatSize(trash.modelData.size))
                        color: Style.text
                        Layout.fillWidth: true
                    }
                    QQC2.Label {
                        visible: trash.useSize
                        text: i18n("at most %1", PrivTools.formatSize(trash.modelData.total * trash.percent / 100))
                        color: Style.subText
                    }
                }
                UsageBar {
                    value: trash.useSize && trash.modelData.size >= 0 && trash.modelData.total > 0
                           ? trash.modelData.size / (trash.modelData.total * trash.percent / 100) : 0
                }
            }
            ExpanderCard {
                iconName: "chronometer"
                title: i18n("Delete old files by themselves")
                subtitle: trash.useTime ? i18np("After %1 day in the trash", "After %1 days in the trash", Number(page.get(trash.path, "Days", 7)))
                                        : i18n("Files stay until you empty the trash")
                switchable: true
                isOn: trash.useTime
                onSwitched: on => PrivTools.trashWrite(trash.path, "UseTimeLimit", on)
                SpinCard {
                    title: i18n("Delete files older than")
                    enabled: trash.useTime
                    from: 1; to: 365
                    suffix: " " + i18nc("unit after a number", "days")
                    fieldWidth: Kirigami.Units.gridUnit * 8
                    value: Number(page.get(trash.path, "Days", 7))
                    onChanged: v => PrivTools.trashWrite(trash.path, "Days", v)
                }
            }
            ExpanderCard {
                iconName: "drive-harddisk"
                title: i18n("Limit the size")
                subtitle: trash.useSize ? i18n("At most %1 % of the drive", Number(trash.percent).toLocaleString(Qt.locale(), "f", trash.percent % 1 === 0 ? 0 : 1))
                                        : i18n("The trash may fill the drive")
                switchable: true
                isOn: trash.useSize
                onSwitched: on => PrivTools.trashWrite(trash.path, "UseSizeLimit", on)
                SliderCard {
                    title: i18n("Share of the drive")
                    subtitle: trash.modelData.total > 0 ? i18n("%1 of %2", PrivTools.formatSize(trash.modelData.total * value / 100), PrivTools.formatSize(trash.modelData.total)) : ""
                    enabled: trash.useSize
                    from: 1; to: 100; stepSize: 1
                    value: trash.percent
                    valueText: Math.round(value) + " %"
                    onChanged: v => PrivTools.trashWrite(trash.path, "Percent", v)
                }
                ComboCard {
                    title: i18n("When the trash is full")
                    enabled: trash.useSize
                    comboWidth: Kirigami.Units.gridUnit * 13
                    model: [
                        { value: 0, text: i18n("Show a warning") },
                        { value: 1, text: i18n("Delete the oldest files") },
                        { value: 2, text: i18n("Delete the biggest files") }
                    ]
                    value: Number(page.get(trash.path, "LimitReachedAction", 0))
                    onActivated: v => PrivTools.trashWrite(trash.path, "LimitReachedAction", v)
                }
            }
        }
    }

    FormDialog {
        id: emptyDialog
        title: i18n("Empty the trash?")
        acceptText: i18n("Empty")
        acceptIcon: "trash-empty"
        destructive: true
        onAccepted: { Sys.start("ktrash6", ["--empty"]); later.restart(); }
        QQC2.Label {
            text: i18n("All files in the trash of every drive are deleted for good. This cannot be undone.")
            wrapMode: Text.Wrap
            Layout.fillWidth: true
        }
    }
    Timer { id: later; interval: 1500; onTriggered: { Sys.touch(); PrivTools.loadTrashes(); } }
}
