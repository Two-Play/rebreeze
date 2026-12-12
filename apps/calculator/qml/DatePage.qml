/*
    Date calculation, as in Windows 11: either the difference between two
    dates (in years, months, weeks and days, and in days altogether), or
    a date plus or minus a number of years, months and days.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import ReBreeze.Calculator
import ReBreeze.Ui

Item {
    id: page

    // "difference" or "add"
    property string kind: "difference"
    property alias from: fromField.date
    property alias to: toField.date
    property bool subtract: false
    property alias years: yearsBox.value
    property alias months: monthsBox.value
    property alias days: daysBox.value

    readonly property var difference: Units.difference(from, to)
    readonly property string differenceText: {
        const d = difference;
        if (d.same) return i18n("Same dates");
        const parts = [];
        if (d.years > 0) parts.push(i18np("%1 year", "%1 years", d.years));
        if (d.months > 0) parts.push(i18np("%1 month", "%1 months", d.months));
        if (d.weeks > 0) parts.push(i18np("%1 week", "%1 weeks", d.weeks));
        if (d.days > 0) parts.push(i18np("%1 day", "%1 days", d.days));
        return parts.join(i18nc("between the parts of a time span", ", "));
    }
    readonly property string totalText: difference.same ? "" : i18np("%1 day", "%1 days", difference.totalDays)
    readonly property string resultDate: Units.add(from, years, months, days, subtract)

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: Kirigami.Units.largeSpacing * 1.5
        spacing: Kirigami.Units.smallSpacing

        QQC2.ComboBox {
            objectName: "dateKind"
            Layout.fillWidth: true
            Layout.maximumWidth: Kirigami.Units.gridUnit * 18
            textRole: "text"
            valueRole: "value"
            model: [{ value: "difference", text: i18n("Difference between dates") },
                    { value: "add", text: i18n("Add or subtract days") }]
            currentIndex: page.kind === "add" ? 1 : 0
            onActivated: page.kind = currentValue
        }

        Caption { text: i18n("From"); Layout.topMargin: Kirigami.Units.gridUnit }
        DateField {
            id: fromField
            objectName: "fromDate"
        }

        // ---- difference ----
        Caption { visible: page.kind === "difference"; text: i18n("To") }
        DateField {
            id: toField
            objectName: "toDate"
            visible: page.kind === "difference"
        }
        Caption { visible: page.kind === "difference"; text: i18n("Difference") }
        QQC2.Label {
            objectName: "differenceText"
            visible: page.kind === "difference"
            text: page.differenceText
            font.pointSize: Kirigami.Theme.defaultFont.pointSize * 1.9
            font.weight: Font.DemiBold
            wrapMode: Text.WordWrap
            Layout.fillWidth: true
        }
        QQC2.Label {
            objectName: "totalDays"
            visible: page.kind === "difference" && page.totalText !== "" && (page.difference.years > 0 || page.difference.months > 0 || page.difference.weeks > 0)
            text: page.totalText
            color: Style.subText
        }

        // ---- add or subtract ----
        RowLayout {
            visible: page.kind === "add"
            Layout.topMargin: Kirigami.Units.largeSpacing
            spacing: Kirigami.Units.gridUnit
            QQC2.RadioButton {
                objectName: "addRadio"
                text: i18n("Add")
                checked: !page.subtract
                onClicked: page.subtract = false
            }
            QQC2.RadioButton {
                objectName: "subtractRadio"
                text: i18n("Subtract")
                checked: page.subtract
                onClicked: page.subtract = true
            }
        }
        GridLayout {
            visible: page.kind === "add"
            columns: 3
            columnSpacing: Kirigami.Units.largeSpacing
            rowSpacing: Kirigami.Units.smallSpacing
            QQC2.Label { text: i18n("Years"); color: Style.subText }
            QQC2.Label { text: i18n("Months"); color: Style.subText }
            QQC2.Label { text: i18n("Days"); color: Style.subText }
            QQC2.SpinBox { id: yearsBox; objectName: "years"; from: 0; to: 999; editable: true }
            QQC2.SpinBox { id: monthsBox; objectName: "months"; from: 0; to: 999; editable: true }
            QQC2.SpinBox { id: daysBox; objectName: "days"; from: 0; to: 99999; editable: true }
        }
        Caption { visible: page.kind === "add"; text: i18n("Date") }
        QQC2.Label {
            objectName: "resultDate"
            visible: page.kind === "add"
            text: Units.longDate(page.resultDate)
            font.pointSize: Kirigami.Theme.defaultFont.pointSize * 1.9
            font.weight: Font.DemiBold
            wrapMode: Text.WordWrap
            Layout.fillWidth: true
        }

        Item { Layout.fillHeight: true }
    }

    component Caption: QQC2.Label {
        color: Style.subText
        Layout.topMargin: Kirigami.Units.largeSpacing
    }
}
