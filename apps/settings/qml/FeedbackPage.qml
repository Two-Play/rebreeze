/*
    Own page "Feedback": everything of the KDE module "User Feedback"
    (kcm_feedback). How much anonymous usage information Plasma may send
    to KDE (PlasmaUserFeedback), what exactly each program sends at that
    level (they describe it themselves with --feedback, as the module
    asks them) and the data sent so far (the audit log of KUserFeedback).

    The choice and its effect sit in one card: the levels on one side
    (each with the number of items it sends), on the other what is sent,
    per program, as marks that are on or off. Pointing at a level shows
    its effect there before choosing it. The data of the last report of
    each program opens in place.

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
    function programName(program) { return programNames[program] || program; }
    function levelText(value) {
        const l = levels.find(l => l.value === value);
        return l ? l.text : "";
    }

    // the level the mouse points at (its effect is shown), -1 for none
    property int hoverLevel: -1
    readonly property int shownLevel: hoverLevel >= 0 ? hoverLevel : level
    readonly property bool previewing: hoverLevel >= 0 && hoverLevel !== level

    // everything the programs can send, per program: [{program, items: [{name, mode}]}]
    readonly property var programs: {
        const out = [];
        for (const s of PrivTools.feedbackSources) {
            let entry = out.find(e => e.program === s.program);
            if (!entry) { entry = { program: s.program, items: [] }; out.push(entry); }
            entry.items.push({ name: s.description, mode: s.mode });
        }
        for (const e of out) e.items.sort((a, b) => a.mode - b.mode);
        return out;
    }
    readonly property int total: PrivTools.feedbackSources.length
    // how many items a level sends
    function countAt(value) {
        return value <= 0 ? 0 : PrivTools.feedbackSources.filter(s => s.mode <= value).length;
    }
    // what the programs send at the chosen level: [{program, items}]
    readonly property var sent: programs.map(p => ({ program: p.program, items: level > 0 ? p.items.filter(i => i.mode <= level).map(i => i.name) : [] }))
                                        .filter(p => p.items.length > 0)
    readonly property var audits: {
        const out = {};
        for (const a of PrivTools.feedbackAudits) out[a.program] = a;
        return out;
    }
    // side by side when there is room, one below the other otherwise
    readonly property bool wide: choiceCard.width >= Kirigami.Units.gridUnit * 36

    Component.onCompleted: PrivTools.loadFeedbackSources()

    QQC2.Label {
        text: i18n("Anonymous information helps KDE improve Plasma. It never contains your files, the websites you visit, names or what you type.")
        color: Style.subText
        wrapMode: Text.Wrap
        Layout.fillWidth: true
        Layout.leftMargin: Kirigami.Units.smallSpacing
        Layout.bottomMargin: Kirigami.Units.smallSpacing
    }

    Rectangle {
        id: choiceCard
        objectName: "feedbackChoice"
        Layout.fillWidth: true
        implicitHeight: grid.implicitHeight
        radius: Style.radius
        color: Style.card
        border.color: Style.cardBorder

        GridLayout {
            id: grid
            width: parent.width
            columns: page.wide ? 2 : 1
            columnSpacing: 0
            rowSpacing: 0

            // ---- the levels ---------------------------------------------
            ColumnLayout {
                id: options
                spacing: 0
                Layout.fillWidth: true
                Layout.preferredWidth: page.wide ? grid.width * 0.46 : grid.width
                Layout.alignment: Qt.AlignTop

                SettingCard {
                    flat: true
                    chevron: false
                    enabled: false
                    opacity: 1
                    iconName: "cloud-upload"
                    title: i18n("What Plasma may send")
                }
                Repeater {
                    model: page.levels
                    delegate: QQC2.AbstractButton {
                        id: option
                        required property var modelData
                        objectName: "feedbackLevel" + modelData.value
                        readonly property bool chosen: page.level === modelData.value
                        readonly property int count: page.countAt(modelData.value)

                        Layout.fillWidth: true
                        implicitHeight: Math.max(Kirigami.Units.gridUnit * 3, optionRow.implicitHeight + topPadding + bottomPadding)
                        leftPadding: Kirigami.Units.gridUnit
                        rightPadding: Kirigami.Units.gridUnit
                        topPadding: Kirigami.Units.smallSpacing * 2
                        bottomPadding: Kirigami.Units.smallSpacing * 2
                        hoverEnabled: true
                        activeFocusOnTab: true
                        Accessible.role: Accessible.RadioButton
                        Accessible.checkable: true
                        Accessible.checked: chosen
                        Accessible.name: modelData.text
                        Accessible.description: modelData.subtitle + " " + countText.text

                        function choose() {
                            if (!chosen) Sys.write("PlasmaUserFeedback", "Global", "FeedbackLevel", modelData.value);
                        }
                        onClicked: choose()
                        onHoveredChanged: {
                            if (hovered) page.hoverLevel = modelData.value;
                            else if (page.hoverLevel === modelData.value) page.hoverLevel = -1;
                        }
                        // keyboard: the focused level shows its effect too
                        onActiveFocusChanged: {
                            if (activeFocus && option.focusReason !== Qt.MouseFocusReason) page.hoverLevel = modelData.value;
                            else if (!activeFocus && !hovered && page.hoverLevel === modelData.value) page.hoverLevel = -1;
                        }

                        background: Rectangle {
                            color: option.down ? Style.cardPressed
                                 : option.hovered ? Style.cardHover
                                 : option.chosen ? Style.alpha(Style.accent, Style.dark ? 0.08 : 0.05) : "transparent"
                            border.width: option.visualFocus ? 2 : 0
                            border.color: Style.accent
                            Behavior on color { ColorAnimation { duration: Style.animDuration / 2 } }
                            Rectangle {
                                anchors.top: parent.top
                                width: parent.width
                                height: 1
                                color: Style.cardBorder
                            }
                        }
                        contentItem: RowLayout {
                            id: optionRow
                            spacing: Kirigami.Units.gridUnit * 0.6
                            QQC2.RadioButton {
                                checked: option.chosen
                                focusPolicy: Qt.NoFocus
                                onClicked: option.choose()
                                Accessible.ignored: true
                                Layout.alignment: Qt.AlignVCenter
                            }
                            ColumnLayout {
                                spacing: 1
                                Layout.fillWidth: true
                                QQC2.Label {
                                    text: option.modelData.text
                                    color: Style.text
                                    font.weight: option.chosen ? Font.DemiBold : Font.Normal
                                    wrapMode: Text.Wrap
                                    Layout.fillWidth: true
                                }
                                QQC2.Label {
                                    text: option.modelData.subtitle
                                    color: Style.subText
                                    font: Kirigami.Theme.smallFont
                                    wrapMode: Text.Wrap
                                    Layout.fillWidth: true
                                }
                            }
                            // the effect of this level at a glance
                            QQC2.Label {
                                id: countText
                                visible: page.total > 0
                                text: i18np("%1 item", "%1 items", option.count)
                                color: option.chosen ? Style.text : Style.subText
                                font: Kirigami.Theme.smallFont
                                Layout.alignment: Qt.AlignVCenter
                            }
                        }
                    }
                }
            }

            // ---- what is sent -------------------------------------------
            Item {
                id: panel
                objectName: "feedbackSummary"
                Layout.fillWidth: true
                Layout.fillHeight: page.wide
                Layout.preferredWidth: page.wide ? grid.width * 0.54 : grid.width
                implicitHeight: panelColumn.implicitHeight + Kirigami.Units.gridUnit * 2

                // a line towards the levels: on the left side by side, on top below
                Rectangle {
                    x: 0
                    y: 0
                    width: page.wide ? 1 : parent.width
                    height: page.wide ? parent.height : 1
                    color: Style.cardBorder
                }
                ColumnLayout {
                    id: panelColumn
                    x: Kirigami.Units.gridUnit
                    y: Kirigami.Units.gridUnit
                    width: parent.width - Kirigami.Units.gridUnit * 2
                    spacing: Kirigami.Units.largeSpacing

                    // the summary: what leaves the computer
                    RowLayout {
                        spacing: Kirigami.Units.largeSpacing
                        Layout.fillWidth: true
                        Kirigami.Icon {
                            source: page.shownLevel > 0 ? "cloud-upload-symbolic" : "security-high-symbolic"
                            isMask: true
                            color: page.shownLevel > 0 ? Style.accent : Style.positive
                            Layout.preferredWidth: Kirigami.Units.iconSizes.smallMedium
                            Layout.preferredHeight: Kirigami.Units.iconSizes.smallMedium
                            Layout.alignment: Qt.AlignTop
                        }
                        ColumnLayout {
                            spacing: 1
                            Layout.fillWidth: true
                            QQC2.Label {
                                objectName: "feedbackHeadline"
                                text: page.shownLevel <= 0 ? i18n("Nothing is sent")
                                    : page.total > 0 ? i18np("Sends %1 of %2 items", "Sends %1 of %2 items", page.countAt(page.shownLevel), page.total)
                                    : i18n("Sends the items of this level")
                                color: Style.text
                                font.weight: Font.DemiBold
                                wrapMode: Text.Wrap
                                Layout.fillWidth: true
                            }
                            QQC2.Label {
                                text: page.previewing ? i18n("Preview of “%1”. Click it to choose it.", page.levelText(page.shownLevel))
                                    : page.shownLevel <= 0 ? i18n("No information leaves this computer.")
                                    : i18n("Ticked items are sent to KDE from time to time.")
                                color: page.previewing ? Style.accent : Style.subText
                                font: Kirigami.Theme.smallFont
                                wrapMode: Text.Wrap
                                Layout.fillWidth: true
                            }
                        }
                    }

                    RowLayout {
                        visible: PrivTools.feedbackLoading && page.total === 0
                        spacing: Kirigami.Units.smallSpacing
                        QQC2.BusyIndicator {
                            running: parent.visible
                            Layout.preferredWidth: Kirigami.Units.iconSizes.smallMedium
                            Layout.preferredHeight: Kirigami.Units.iconSizes.smallMedium
                        }
                        QQC2.Label {
                            text: i18n("Asking the programs what they send…")
                            color: Style.subText
                            wrapMode: Text.Wrap
                            Layout.fillWidth: true
                        }
                    }
                    QQC2.Label {
                        visible: !PrivTools.feedbackLoading && page.total === 0
                        text: i18n("No program on this computer says what it would send.")
                        color: Style.subText
                        wrapMode: Text.Wrap
                        Layout.fillWidth: true
                    }

                    // per program: every item, ticked when it is sent
                    Repeater {
                        model: page.programs
                        delegate: ColumnLayout {
                            id: group
                            required property var modelData
                            readonly property var audit: page.audits[modelData.program]
                            readonly property int sentCount: page.shownLevel <= 0 ? 0 : modelData.items.filter(i => i.mode <= page.shownLevel).length
                            property bool showData: false
                            spacing: Kirigami.Units.smallSpacing
                            Layout.fillWidth: true
                            Layout.topMargin: Kirigami.Units.smallSpacing

                            RowLayout {
                                Layout.fillWidth: true
                                QQC2.Label {
                                    textFormat: Text.PlainText
                                    text: page.programName(group.modelData.program)
                                    color: Style.text
                                    font.weight: Font.DemiBold
                                    elide: Text.ElideRight
                                    Layout.fillWidth: true
                                }
                                QQC2.Label {
                                    text: i18n("%1 of %2", group.sentCount, group.modelData.items.length)
                                    color: Style.subText
                                    font: Kirigami.Theme.smallFont
                                }
                            }
                            Flow {
                                id: chips
                                spacing: Kirigami.Units.smallSpacing
                                Layout.fillWidth: true
                                Repeater {
                                    model: group.modelData.items
                                    delegate: Rectangle {
                                        id: chip
                                        required property var modelData
                                        readonly property bool on: page.shownLevel > 0 && modelData.mode <= page.shownLevel
                                        readonly property bool onNow: page.level > 0 && modelData.mode <= page.level
                                        // differs from the chosen level while a level is previewed
                                        readonly property bool changes: page.previewing && on !== onNow

                                        // as wide as its text, at most the whole line (then it elides)
                                        readonly property bool clipped: Math.ceil(chipRow.implicitWidth) + Kirigami.Units.largeSpacing * 2 + 1 > chips.width
                                        width: clipped ? chips.width : Math.ceil(chipRow.implicitWidth) + Kirigami.Units.largeSpacing * 2 + 1
                                        height: chipRow.implicitHeight + Kirigami.Units.smallSpacing * 2
                                        radius: height / 2
                                        color: on ? Style.accentSoft : "transparent"
                                        border.width: changes ? 2 : 1
                                        border.color: changes ? Style.accent : on ? Style.selectedBorder : Style.chipBorder
                                        Behavior on color { ColorAnimation { duration: Style.animDuration / 2 } }
                                        Accessible.role: Accessible.StaticText
                                        Accessible.name: modelData.name + ", " + (on ? i18n("sent") : i18n("not sent"))

                                        RowLayout {
                                            id: chipRow
                                            x: Kirigami.Units.largeSpacing
                                            anchors.verticalCenter: parent.verticalCenter
                                            width: parent.width - Kirigami.Units.largeSpacing * 2
                                            spacing: Kirigami.Units.smallSpacing
                                            Kirigami.Icon {
                                                source: chip.on ? "checkmark-symbolic" : "list-remove-symbolic"
                                                isMask: true
                                                color: chip.on ? Style.accent : Style.subText
                                                opacity: chip.on ? 1 : 0.7
                                                Layout.preferredWidth: Kirigami.Units.iconSizes.small
                                                Layout.preferredHeight: Kirigami.Units.iconSizes.small
                                            }
                                            QQC2.Label {
                                                text: chip.modelData.name
                                                textFormat: Text.PlainText
                                                color: chip.on ? Style.text : Style.subText
                                                font: Kirigami.Theme.smallFont
                                                elide: chip.clipped ? Text.ElideRight : Text.ElideNone
                                                Layout.fillWidth: true
                                            }
                                        }
                                        HoverHandler { id: chipHover }
                                        QQC2.ToolTip.visible: chipHover.hovered
                                        QQC2.ToolTip.delay: Kirigami.Units.toolTipDelay
                                        QQC2.ToolTip.text: chip.modelData.name + "\n" + i18n("Sent from “%1” on", page.levelText(chip.modelData.mode))
                                    }
                                }
                            }

                            // what this program really sent last time
                            RowLayout {
                                visible: !!group.audit
                                spacing: Kirigami.Units.smallSpacing
                                Layout.fillWidth: true
                                QQC2.ToolButton {
                                    id: dataButton
                                    objectName: "feedbackData-" + group.modelData.program
                                    text: i18n("Data of the last report")
                                    checkable: true
                                    checked: group.showData
                                    onToggled: group.showData = checked
                                    contentItem: RowLayout {
                                        spacing: Kirigami.Units.smallSpacing
                                        QQC2.Label {
                                            text: dataButton.text
                                            color: Style.accent
                                            font: Kirigami.Theme.smallFont
                                            elide: Text.ElideRight
                                            Layout.fillWidth: true
                                        }
                                        Chevron {
                                            open: group.showData
                                            color: Style.accent
                                        }
                                    }
                                    background: Rectangle {
                                        radius: Style.radiusSmall
                                        color: dataButton.down ? Style.cardPressed : dataButton.hovered ? Style.cardHover : "transparent"
                                        border.width: dataButton.visualFocus ? 2 : 0
                                        border.color: Style.accent
                                    }
                                    Accessible.role: Accessible.ButtonDropDown
                                    Layout.maximumWidth: implicitWidth
                                    Layout.fillWidth: true
                                    Layout.leftMargin: -leftPadding
                                }
                                QQC2.Label {
                                    text: group.audit ? Qt.formatDateTime(new Date(group.audit.latest), Qt.locale().dateTimeFormat(Locale.ShortFormat)) : ""
                                    color: Style.subText
                                    font: Kirigami.Theme.smallFont
                                    elide: Text.ElideRight
                                    Layout.fillWidth: true
                                }
                                QQC2.ToolButton {
                                    icon.name: "folder-open-symbolic"
                                    display: QQC2.AbstractButton.IconOnly
                                    text: i18n("Data sent by %1", page.programName(group.modelData.program))
                                    onClicked: Qt.openUrlExternally("file://" + group.audit.path)
                                    QQC2.ToolTip.visible: hovered
                                    QQC2.ToolTip.delay: Kirigami.Units.toolTipDelay
                                    QQC2.ToolTip.text: text + "\n" + i18n("Every report that left this computer") + " – " + i18np("%1 report", "%1 reports", group.audit ? group.audit.count : 0)
                                    Accessible.name: text
                                }
                            }
                            Rectangle {
                                visible: group.showData && !!group.audit
                                Layout.fillWidth: true
                                implicitHeight: reportColumn.implicitHeight + Kirigami.Units.largeSpacing * 2
                                radius: Style.radiusSmall
                                color: Style.track
                                border.color: Style.cardBorder
                                ColumnLayout {
                                    id: reportColumn
                                    x: Kirigami.Units.largeSpacing
                                    y: Kirigami.Units.largeSpacing
                                    width: parent.width - Kirigami.Units.largeSpacing * 2
                                    spacing: Kirigami.Units.largeSpacing
                                    QQC2.Label {
                                        text: i18n("What was sent, at the level chosen then. Greyed out: not sent at the level shown.")
                                        color: Style.subText
                                        font: Kirigami.Theme.smallFont
                                        wrapMode: Text.Wrap
                                        Layout.fillWidth: true
                                    }
                                    Repeater {
                                        model: group.showData && group.audit ? group.audit.report : []
                                        delegate: ColumnLayout {
                                            required property var modelData
                                            readonly property bool on: page.shownLevel > 0 && modelData.mode <= page.shownLevel
                                            spacing: 1
                                            opacity: on ? 1 : 0.5
                                            Layout.fillWidth: true
                                            QQC2.Label {
                                                text: parent.modelData.description || parent.modelData.id
                                                textFormat: Text.PlainText
                                                color: Style.subText
                                                font: Kirigami.Theme.smallFont
                                                wrapMode: Text.Wrap
                                                Layout.fillWidth: true
                                            }
                                            QQC2.Label {
                                                text: parent.modelData.value
                                                color: Style.text
                                                font.family: "monospace"
                                                font.pointSize: Kirigami.Theme.smallFont.pointSize
                                                wrapMode: Text.WrapAtWordBoundaryOrAnywhere
                                                textFormat: Text.PlainText
                                                Layout.fillWidth: true
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    SectionLabel { text: i18n("More") }
    SettingCard {
        iconName: "internet-services"
        title: i18n("Privacy policy of KDE")
        subtitle: "kde.org/privacypolicy-apps"
        onClicked: Qt.openUrlExternally("https://kde.org/privacypolicy-apps.php")
    }
}
