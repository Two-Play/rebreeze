/*
    A short message at the bottom of the window that goes away by itself:
    what a clean-up freed, or what went wrong.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import ReBreeze.Ui

QQC2.Popup {
    id: toast
    property string text
    property string tone: "positive"
    function show(message, kind) {
        text = message;
        tone = kind || "positive";
        open();
        hide.restart();
    }

    parent: QQC2.Overlay.overlay
    x: Math.round((parent.width - width) / 2)
    y: parent.height - height - Kirigami.Units.gridUnit * 1.5
    width: Math.min(parent.width - Kirigami.Units.gridUnit * 4, row.implicitWidth + leftPadding + rightPadding)
    padding: Kirigami.Units.largeSpacing
    leftPadding: Kirigami.Units.gridUnit
    rightPadding: Kirigami.Units.gridUnit
    closePolicy: QQC2.Popup.CloseOnEscape | QQC2.Popup.CloseOnPressOutside
    modal: false
    focus: false

    Timer { id: hide; interval: 6000; onTriggered: toast.close() }

    background: Rectangle {
        radius: Style.radius
        color: Style.window
        border.color: Style.alpha(toast.tone === "negative" ? Style.negative : Style.positive, 0.6)
    }
    contentItem: RowLayout {
        id: row
        spacing: Kirigami.Units.largeSpacing
        Kirigami.Icon {
            source: toast.tone === "negative" ? "dialog-error" : "dialog-ok"
            color: toast.tone === "negative" ? Style.negative : Style.positive
            isMask: true
            Layout.preferredWidth: Kirigami.Units.iconSizes.small
            Layout.preferredHeight: Kirigami.Units.iconSizes.small
        }
        QQC2.Label {
            objectName: "toastText"
            text: toast.text
            color: Style.text
            wrapMode: Text.WordWrap
            Layout.maximumWidth: Kirigami.Units.gridUnit * 30
        }
    }
}
