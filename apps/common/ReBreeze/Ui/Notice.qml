/*
    A short message inside a page: information, a warning or an error,
    on a tinted card. An optional button acts on it.

    Notice { type: "warning"; text: i18n("…"); actionText: i18n("Fix"); onAction: … }
    Notice { type: "error"; title: i18n("Memory almost full"); text: i18n("Close apps …") }

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami

Rectangle {
    id: notice
    // "info", "positive", "warning" or "error"
    property string type: "info"
    // an optional bold first line; text then is the quieter explanation
    property string title
    property string text
    property string actionText
    signal action()

    Accessible.role: Accessible.AlertMessage
    Accessible.name: title !== "" ? title : text
    Accessible.description: title !== "" ? text : ""

    readonly property color tone: type === "error" ? Style.negative
                                : type === "warning" ? Style.neutral
                                : type === "positive" ? Style.positive : Style.accent

    Layout.fillWidth: true
    implicitHeight: row.implicitHeight + Kirigami.Units.largeSpacing * 2
    radius: Style.radius
    color: Style.alpha(tone, Style.dark ? 0.16 : 0.1)
    border.color: Style.alpha(tone, 0.35)

    RowLayout {
        id: row
        anchors.fill: parent
        anchors.margins: Kirigami.Units.largeSpacing
        anchors.leftMargin: Kirigami.Units.gridUnit
        spacing: Kirigami.Units.gridUnit * 0.8
        Kirigami.Icon {
            source: notice.type === "error" ? "dialog-error-symbolic"
                  : notice.type === "warning" ? "dialog-warning-symbolic"
                  : notice.type === "positive" ? "dialog-positive-symbolic" : "dialog-information-symbolic"
            // in its own colours, not as a mask: Breeze has no "-symbolic"
            // variants of these (6.33) and its dialog-* icons are a filled
            // square with a white sign, which a mask turns into a plain square
            Layout.preferredWidth: Kirigami.Units.iconSizes.smallMedium
            Layout.preferredHeight: Kirigami.Units.iconSizes.smallMedium
        }
        ColumnLayout {
            spacing: 1
            Layout.fillWidth: true
            QQC2.Label {
                textFormat: Text.PlainText
                visible: notice.title !== ""
                text: notice.title
                color: Style.text
                font.weight: Font.DemiBold
                elide: Text.ElideRight
                Layout.fillWidth: true
            }
            QQC2.Label {
                textFormat: Text.PlainText
                text: notice.text
                color: notice.title !== "" ? Style.subText : Style.text
                wrapMode: Text.Wrap
                Layout.fillWidth: true
            }
        }
        QQC2.Button {
            visible: notice.actionText !== ""
            text: notice.actionText
            onClicked: notice.action()
        }
    }
}
