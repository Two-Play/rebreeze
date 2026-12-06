/*
    Do not disturb (Plasma notifications).
    SPDX-License-Identifier: LGPL-2.1-or-later
*/
import QtQuick
import org.kde.notificationmanager as NotificationManager

Item {
    readonly property bool doNotDisturb: {
        const until = settings.notificationsInhibitedUntil;
        return (until && !isNaN(until.getTime()) && until > now) || settings.notificationsInhibitedByApplication;
    }
    property date now: new Date()

    NotificationManager.Settings { id: settings; live: true }
    // the end of a timed "do not disturb" changes the state without a signal
    Timer { interval: 60000; running: true; repeat: true; onTriggered: now = new Date() }

    function setDoNotDisturb(on) {
        if (on) {
            const d = new Date();
            d.setFullYear(d.getFullYear() + 1);   // "until turned off", like Plasma
            settings.notificationsInhibitedUntil = d;
        } else {
            settings.notificationsInhibitedUntil = new Date(NaN);
            settings.revokeApplicationInhibitions();
        }
        settings.save();
        now = new Date();
    }
}
