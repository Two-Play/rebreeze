/*
    Anthrazit: Inhalt der Bildschirmanzeige.
    Der Balken gleitet weich zum neuen Wert, die Zahl zählt mit, das Symbol
    federt kurz bei jeder Änderung.

    Basis: Plasma 6.8, OsdItem.qml
    SPDX-FileCopyrightText: 2014 Martin Klapetek <mklapetek@kde.org>
    SPDX-FileCopyrightText: 2019 Kai Uwe Broulik <kde@broulik.de>
    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import QtQuick.Layouts

import org.kde.plasma.extras as PlasmaExtras
import org.kde.kirigami as Kirigami

RowLayout {
    id: root

    property int timeout: 1800
    property var osdValue
    property int osdMaxValue: 100
    property string osdAdditionalText: ""
    property string icon
    property bool showingProgress: false

    // Zielwert und weich nachgeführter Anzeigewert. In den ersten Momenten
    // nach dem Einblenden springt der Balken direkt auf den Wert (Plasma setzt
    // die Werte beim Öffnen in mehreren Schritten); danach gleitet er.
    readonly property real targetValue: showingProgress ? Math.max(0, Number(osdValue) || 0) : 0
    property real shownValue: targetValue
    property bool settling: true
    Behavior on shownValue {
        enabled: !root.settling
        NumberAnimation { duration: 260; easing.type: Easing.OutCubic }
    }
    Timer {
        id: settleTimer
        interval: 300
        onTriggered: root.settling = false
    }
    function settle() {
        settling = true;
        shownValue = Qt.binding(() => root.targetValue);   // Bindung bleibt erhalten
        settleTimer.restart();
    }
    Connections {
        target: root.Window.window
        function onVisibleChanged() { root.settle(); }
    }

    function formatPercent(number) {
        return i18nc("Percentage value", "%1%", number);
    }

    // Sanftes Vergrößern des Symbols – nur bei der ersten Änderung nach einer
    // Pause. Beim Drehen am Lautstärkerad kommen viele Änderungen schnell
    // hintereinander, dann bleibt das Symbol ruhig.
    readonly property int bumpPause: 2500
    property double lastChange: 0
    onOsdValueChanged: {
        const now = Date.now();
        if (now - lastChange > bumpPause) bump.restart();
        lastChange = now;
    }
    SequentialAnimation {
        id: bump
        NumberAnimation { target: iconBox; property: "scale"; to: 1.1; duration: 260; easing.type: Easing.OutCubic }
        NumberAnimation { target: iconBox; property: "scale"; to: 1.0; duration: 520; easing.type: Easing.InOutCubic }
    }

    spacing: Kirigami.Units.largeSpacing

    // Symbolwechsel (stumm, leise, laut …): altes Symbol schrumpft und blendet
    // aus, neues wächst aus der Mitte ein.
    readonly property string iconSource: root.icon + (Application.layoutDirection === Qt.RightToLeft ? "-rtl" : "")
    property string lastIconSource: ""
    onIconSourceChanged: {
        if (lastIconSource !== "" && lastIconSource !== iconSource) {
            previousIcon.source = lastIconSource;
            swap.restart();
        }
        lastIconSource = iconSource;
    }
    Component.onCompleted: {
        lastIconSource = iconSource;
        settle();
    }

    ParallelAnimation {
        id: swap
        NumberAnimation { target: previousIcon; property: "opacity"; from: 1; to: 0; duration: 220; easing.type: Easing.InCubic }
        NumberAnimation { target: previousIcon; property: "scale"; from: 1; to: 0.5; duration: 220; easing.type: Easing.InCubic }
        NumberAnimation { target: iconItem; property: "opacity"; from: 0; to: 1; duration: 320; easing.type: Easing.OutCubic }
        NumberAnimation { target: iconItem; property: "scale"; from: 0.5; to: 1; duration: 420; easing.type: Easing.OutBack; easing.overshoot: 1.6 }
        NumberAnimation { target: iconItem; property: "rotation"; from: -20; to: 0; duration: 420; easing.type: Easing.OutBack }
    }

    Item {
        id: iconBox
        Layout.leftMargin: Kirigami.Units.smallSpacing
        Layout.preferredWidth: Kirigami.Units.iconSizes.medium
        Layout.preferredHeight: Kirigami.Units.iconSizes.medium
        Layout.alignment: Qt.AlignVCenter
        visible: iconItem.valid

        Kirigami.Icon {
            id: previousIcon
            anchors.fill: parent
            opacity: 0
        }
        Kirigami.Icon {
            id: iconItem
            anchors.fill: parent
            source: root.iconSource
        }
    }

    ColumnLayout {
        spacing: Kirigami.Units.smallSpacing
        Layout.fillWidth: true
        Layout.fillHeight: true
        Layout.topMargin: Kirigami.Units.smallSpacing
        Layout.bottomMargin: Kirigami.Units.smallSpacing
        Layout.alignment: Qt.AlignVCenter

        PlasmaExtras.Heading {
            Layout.fillWidth: true
            Layout.leftMargin: iconItem.valid ? 0 : Kirigami.Units.smallSpacing
            Layout.rightMargin: Kirigami.Units.smallSpacing
            level: 3
            horizontalAlignment: Text.AlignHCenter
            verticalAlignment: Text.AlignVCenter
            textFormat: Text.PlainText
            wrapMode: Text.NoWrap
            elide: Text.ElideRight
            text: (root.showingProgress ? root.osdAdditionalText : root.osdValue) ?? ""
            visible: text != ""
        }

        RowLayout {
            visible: root.showingProgress
            spacing: Kirigami.Units.largeSpacing

            // Balken: abgerundete Spur, Akzentfüllung mit Glanzpunkt am Ende
            Item {
                id: bar
                Layout.fillWidth: true
                Layout.minimumWidth: 0
                Layout.preferredHeight: 6
                Layout.alignment: Qt.AlignVCenter

                readonly property real fraction: root.osdMaxValue > 0
                    ? Math.min(1, root.shownValue / root.osdMaxValue) : 0

                Rectangle {
                    anchors.fill: parent
                    radius: height / 2
                    color: Kirigami.Theme.textColor
                    opacity: 0.16
                }
                Rectangle {
                    id: fill
                    height: parent.height
                    width: Math.max(height, parent.width * bar.fraction)
                    visible: bar.fraction > 0
                    radius: height / 2
                    color: root.shownValue > 125 ? Kirigami.Theme.negativeTextColor
                         : root.shownValue > 100 ? Kirigami.Theme.neutralTextColor
                         : Kirigami.Theme.focusColor
                    Behavior on color { ColorAnimation { duration: 200 } }
                }
                // Griff am Ende der Füllung
                Rectangle {
                    width: 14; height: 14; radius: 7
                    anchors.verticalCenter: parent.verticalCenter
                    x: Math.max(0, Math.min(parent.width - width, fill.width - width / 2))
                    color: fill.color
                    border.width: 3
                    border.color: Qt.darker(Kirigami.Theme.backgroundColor, 1.1)
                    visible: bar.fraction > 0
                }
            }

            TextMetrics {
                id: widestLabelSize
                text: root.formatPercent(root.osdMaxValue)
                font: percentageLabel.font
            }

            PlasmaExtras.Heading {
                id: percentageLabel
                Layout.rightMargin: Kirigami.Units.smallSpacing
                Layout.fillHeight: true
                Layout.preferredWidth: Math.ceil(widestLabelSize.advanceWidth)
                Layout.alignment: Qt.AlignVCenter
                level: 3
                horizontalAlignment: Text.AlignRight
                verticalAlignment: Text.AlignVCenter
                // zählt mit dem Balken mit
                text: root.formatPercent(Math.round(root.shownValue))
                textFormat: Text.PlainText
                wrapMode: Text.NoWrap
                font.features: Object.assign({}, Kirigami.Theme.defaultFont.features, { "tnum": 1 })
                color: root.targetValue <= 100 ? Kirigami.Theme.textColor
                     : root.targetValue <= 125 ? Kirigami.Theme.neutralTextColor
                     : Kirigami.Theme.negativeTextColor
            }
        }
    }
}
