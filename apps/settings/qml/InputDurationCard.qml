/*
    A card to pick a time span from a list ("5 minutes", "Never") with a
    "Custom…" entry that asks for any number of minutes or seconds, like
    the time lists of the KDE power module. Values are in seconds.

    InputDurationCard { title: …; presets: [60, 300]; never: 0; value: x; onActivated: v => … }

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import ReBreeze.Ui

SettingCard {
    id: card

    property var presets: []
    property int value: 0
    // the value meaning "never" / "off" (shown first), or undefined for none
    property var never: undefined
    property string neverText: i18n("Never")
    // extra fixed entries shown first: [{value, text}]
    property var extra: []
    // text of a value; the default shows seconds, minutes or hours
    property var format: s => card.durationText(s)
    signal activated(int value)

    chevron: false

    function durationText(s) {
        if (s < 60) return i18np("%1 second", "%1 seconds", s);
        if (s < 3600 || s % 3600 !== 0) return i18np("%1 minute", "%1 minutes", Math.round(s / 60));
        return i18np("%1 hour", "%1 hours", s / 3600);
    }
    readonly property var entries: {
        const list = card.extra.slice();
        if (card.never !== undefined) list.push({ value: card.never, text: card.neverText });
        const values = card.presets.slice();
        const known = list.some(e => e.value === card.value);
        if (!known && values.indexOf(card.value) < 0) values.push(card.value);
        values.sort((a, b) => a - b);
        for (const v of values) list.push({ value: v, text: card.format(v) });
        list.push({ value: -1000, text: i18n("Custom…") });
        return list;
    }

    QQC2.ComboBox {
        id: combo
        wheelEnabled: false
        implicitWidth: Kirigami.Units.gridUnit * 11
        model: card.entries
        textRole: "text"
        valueRole: "value"
        currentIndex: card.entries.findIndex(e => e.value === card.value)
        onActivated: {
            if (currentValue === -1000) {
                currentIndex = Qt.binding(() => card.entries.findIndex(e => e.value === card.value));
                minutes.value = Math.max(1, Math.round(card.value / 60));
                dialog.open();
                return;
            }
            card.activated(currentValue);
        }
        Accessible.name: card.title
    }

    FormDialog {
        id: dialog
        title: card.title
        acceptText: i18n("Set")
        onAccepted: card.activated(unit.currentIndex === 0 ? minutes.value * 60 : minutes.value)
        RowLayout {
            spacing: Kirigami.Units.smallSpacing
            QQC2.SpinBox {
                id: minutes
                from: 1; to: 9999
                editable: true
                Accessible.name: i18n("Duration")
            }
            QQC2.ComboBox {
                id: unit
                model: [i18n("minutes"), i18n("seconds")]
                Accessible.name: i18n("Unit")
            }
        }
    }
}
