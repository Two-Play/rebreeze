/*
    HDR calibration of one screen (Display page), the steps of KDE's HDR
    calibrator: 1. the brightest the screen can show (a dot on a square of
    the brightest white, made darker until it is barely visible), 2. how
    bright normal content (100 % on the brightness slider) is, next to
    test gradients, 3. a summary, and whether games and apps under Wine or
    Proton may assume this calibration. Writes the same values: the peak brightness
    override and the SDR brightness of the screen (kscreen-doctor), and
    kwinrc [Windows_HDR] Reference and MaxLuminance.

    The test patterns need HDR pixels; InputHdr marks the pattern windows
    so (Wayland colour management). Without it the steps still work, but
    the patterns cannot go brighter than normal white.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import ReBreeze.Settings
import ReBreeze.Ui

Window {
    id: root

    // the output from DisplayPage (kscreen-doctor -j plus its text block)
    required property var output
    signal finished()

    title: i18n("HDR calibration")
    color: "black"
    visible: false

    readonly property string key: "output." + output.name + "."
    // numbers of a line of `kscreen-doctor -o`, e.g. "600, overridden with: 800"
    function numbers(line) {
        return String(line || "").match(/\d+(\.\d+)?/g)?.map(Number) || [];
    }
    readonly property var peakLine: numbers(output.text ? output.text["Peak brightness"] : "")
    readonly property int maxAverage: numbers(output.text ? output.text["Max average brightness"] : "")[0] || 0
    property int oldPeak: 0
    property int oldSdr: 0
    property int oldBrightness: 100
    property int peak: 1000
    property int sdr: 200
    property int step: 0
    property bool done: false
    readonly property bool patterns: InputHdr.available
    readonly property real tenPercent: Math.sqrt(width * height * 0.1)

    function apply(list) {
        Sys.run("kscreen-doctor", list);
    }
    function start() {
        const stored = output.stored || {};
        const override = stored.maxPeakBrightnessOverride || (peakLine.length > 1 ? peakLine[1] : 0);
        oldPeak = Math.round(override || peakLine[0] || 0);
        oldSdr = Math.round(output["sdr-brightness"] || numbers(output.text ? output.text["SDR brightness"] : "")[0] || 200);
        oldBrightness = Math.round((output.brightness ?? 1) * 100);
        sdr = oldSdr;
        // while looking for the brightest white, KWin must not limit it
        // and the page must be shown at full brightness
        apply([key + "maxBrightnessOverride.2000", key + "brightness.100"]);
        peak = Math.max(100, Math.min(2000, oldPeak || 1000));
        for (const s of Qt.application.screens) {
            if (s.name === output.name) {
                root.screen = s;
                break;
            }
        }
        root.showFullScreen();
    }
    function cancel() {
        if (done) return;
        done = true;
        const list = [key + "sdr-brightness." + oldSdr, key + "brightness." + oldBrightness];
        if (oldPeak > 0) list.unshift(key + "maxBrightnessOverride." + oldPeak);
        apply(list);
        root.close();
        root.finished();
    }
    function finish(forWindowsApps) {
        done = true;
        apply([key + "maxBrightnessOverride." + peak, key + "sdr-brightness." + sdr]);
        if (forWindowsApps) {
            Sys.write("kwinrc", "Windows_HDR", "Reference", sdr);
            Sys.write("kwinrc", "Windows_HDR", "MaxLuminance", peak);
            Sys.emitSignal("/KWin", "org.kde.KWin", "reloadConfig");
        }
        root.close();
        root.finished();
    }
    function next() {
        if (step === 0) {
            sdr = Math.min(peak, sdr);
            apply([key + "maxBrightnessOverride." + peak, key + "sdr-brightness." + sdr]);
        } else {
            apply([key + "sdr-brightness." + sdr]);
        }
        step += 1;
    }
    onClosing: cancel()
    // the normal brightness is applied while dragging, a little delayed
    Timer {
        id: sdrApply
        interval: 150
        onTriggered: root.apply([root.key + "sdr-brightness." + root.sdr])
    }

    Shortcut {
        sequence: "Escape"
        onActivated: root.cancel()
    }

    // a window whose white is maxNits bright (an HDR pattern); ref: the
    // nits of normal white, hdr: whether patterns can be shown at all
    component Pattern: WindowContainer {
        id: pattern
        property int maxNits: 1000
        property int ref: 200
        property bool hdr: false
        property color fill: "white"
        default property alias content: inner.data
        window: Window {
            id: inner
            visible: true
            color: pattern.fill
            width: pattern.width
            height: pattern.height
            onVisibleChanged: if (visible) mark()
            function mark() {
                if (pattern.hdr && inner.visible) InputHdr.setLinear(inner, pattern.ref, pattern.maxNits);
            }
            Component.onCompleted: Qt.callLater(mark)
        }
        onMaxNitsChanged: inner.mark()
        onRefChanged: inner.mark()
    }

    component Hint: QQC2.Label {
        color: "white"
        wrapMode: Text.Wrap
        horizontalAlignment: Text.AlignHCenter
        Layout.fillWidth: true
        Layout.alignment: Qt.AlignHCenter
    }

    StackLayout {
        anchors.fill: parent
        currentIndex: root.step

        // ---- 1. the brightest white ------------------------------------
        Item {
            ColumnLayout {
                anchors.centerIn: parent
                spacing: Kirigami.Units.largeSpacing
                Pattern {
                    ref: root.sdr
                    hdr: root.patterns
                    objectName: "peakPattern"
                    Layout.alignment: Qt.AlignHCenter
                    Layout.preferredWidth: root.tenPercent
                    Layout.preferredHeight: root.tenPercent
                    // white as bright as the screen goes
                    maxNits: 10000
                    Pattern {
                        ref: root.sdr
                        hdr: root.patterns
                        anchors.centerIn: parent
                        width: root.tenPercent * 0.5
                        height: root.tenPercent * 0.5
                        fill: "transparent"
                        // the dot is exactly "peak" bright: 1.0 is 2550 nits
                        maxNits: 2550
                        Rectangle {
                            anchors.fill: parent
                            radius: width / 2
                            readonly property real level: Math.min(1, root.peak / 2550)
                            color: Qt.rgba(level, level, level, 1)
                        }
                    }
                }
                Hint {
                    Layout.maximumWidth: root.tenPercent * 2.5
                    text: i18n("Move the slider until the dot in the square is only just visible. That is the brightest your screen can show.")
                }
                RowLayout {
                    Layout.alignment: Qt.AlignHCenter
                    spacing: Kirigami.Units.smallSpacing
                    QQC2.Slider {
                        objectName: "peakSlider"
                        Layout.preferredWidth: root.tenPercent
                        from: 100; to: 2000; stepSize: 10
                        value: root.peak
                        onMoved: root.peak = Math.round(value)
                        Accessible.name: i18n("Brightest white")
                    }
                    QQC2.SpinBox {
                        from: 100; to: 2000; stepSize: 10
                        value: root.peak
                        editable: true
                        onValueModified: root.peak = value
                        Accessible.name: i18n("Brightest white")
                    }
                    QQC2.Label { color: "white"; text: i18n("nits") }
                }
            }
        }

        // ---- 2. normal white -------------------------------------------
        Item {
            ColumnLayout {
                anchors.centerIn: parent
                spacing: Kirigami.Units.largeSpacing
                RowLayout {
                    Layout.alignment: Qt.AlignHCenter
                    spacing: Kirigami.Units.largeSpacing
                    // HDR: from black up to the brightest white
                    Rectangle {
                        Layout.preferredWidth: root.tenPercent * 1.2
                        Layout.preferredHeight: root.tenPercent * 0.8
                        color: "white"
                        Pattern {
                            ref: root.sdr
                            hdr: root.patterns
                            anchors.fill: parent
                            anchors.margins: 20
                            fill: "black"
                            maxNits: root.peak
                            Column {
                                anchors.fill: parent
                                spacing: 4
                                Repeater {
                                    model: ["white", "red", "lime", "blue"]
                                    delegate: Rectangle {
                                        required property string modelData
                                        width: parent.width
                                        height: (parent.height - 12) / 4
                                        gradient: Gradient {
                                            orientation: Gradient.Horizontal
                                            GradientStop { position: 0; color: "black" }
                                            GradientStop { position: 1; color: modelData }
                                        }
                                    }
                                }
                            }
                        }
                    }
                    // normal content: from black up to normal white
                    Rectangle {
                        Layout.preferredWidth: root.tenPercent * 1.2
                        Layout.preferredHeight: root.tenPercent * 0.8
                        color: "white"
                        Rectangle {
                            anchors.fill: parent
                            anchors.margins: 20
                            color: "black"
                            Column {
                                anchors.fill: parent
                                spacing: 4
                                Repeater {
                                    model: ["white", "red", "lime", "blue"]
                                    delegate: Rectangle {
                                        required property string modelData
                                        width: parent.width
                                        height: (parent.height - 12) / 4
                                        gradient: Gradient {
                                            orientation: Gradient.Horizontal
                                            GradientStop { position: 0; color: "black" }
                                            GradientStop { position: 1; color: modelData }
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
                Hint {
                    Layout.maximumWidth: root.tenPercent * 2.5
                    text: i18n("How bright 100 % on the normal brightness slider is. Make it as bright as you would ever use it, as long as the gradients stay smooth.")
                        + (root.maxAverage > 0 && root.maxAverage < root.peak
                           ? "\n" + i18n("To avoid the brightness changing by itself, stay below the screen's highest average brightness of %1 nits.", root.maxAverage) : "")
                }
                RowLayout {
                    Layout.alignment: Qt.AlignHCenter
                    spacing: Kirigami.Units.smallSpacing
                    QQC2.Slider {
                        objectName: "sdrSlider"
                        Layout.preferredWidth: root.tenPercent
                        from: 50; to: root.peak; stepSize: 10
                        value: root.sdr
                        onMoved: { root.sdr = Math.round(value); sdrApply.restart(); }
                        Accessible.name: i18n("Normal white")
                    }
                    QQC2.SpinBox {
                        from: 50; to: root.peak; stepSize: 10
                        value: root.sdr
                        editable: true
                        onValueModified: { root.sdr = value; sdrApply.restart(); }
                        Accessible.name: i18n("Normal white")
                    }
                    QQC2.Label { color: "white"; text: i18n("nits") }
                }
            }
        }

        // ---- 3. summary ------------------------------------------------
        Item {
            ColumnLayout {
                anchors.centerIn: parent
                spacing: Kirigami.Units.largeSpacing
                RowLayout {
                    Layout.alignment: Qt.AlignHCenter
                    spacing: Kirigami.Units.largeSpacing
                    ColumnLayout {
                        Pattern {
                            ref: root.sdr
                            hdr: root.patterns
                            Layout.preferredWidth: root.tenPercent * 0.6
                            Layout.preferredHeight: root.tenPercent * 0.6
                            maxNits: root.peak
                        }
                        QQC2.Label { color: "white"; text: i18n("Brightest: %1 nits", root.peak); Layout.alignment: Qt.AlignHCenter }
                    }
                    ColumnLayout {
                        Rectangle {
                            Layout.preferredWidth: root.tenPercent * 0.6
                            Layout.preferredHeight: root.tenPercent * 0.6
                            color: "white"
                        }
                        QQC2.Label { color: "white"; text: i18n("Normal white: %1 nits", root.sdr); Layout.alignment: Qt.AlignHCenter }
                    }
                }
                QQC2.CheckBox {
                    id: forWindows
                    objectName: "forWindows"
                    Layout.alignment: Qt.AlignHCenter
                    checked: true
                    text: i18n("Games and apps under Wine or Proton may assume this calibration")
                    palette.windowText: "white"
                }
                Hint {
                    Layout.maximumWidth: root.tenPercent * 2.5
                    text: i18n("Many games and apps under Wine or Proton have their own HDR calibration, which conflicts with this one. With this option their own settings work as expected on this screen.")
                }
            }
        }
    }

    // ---- Buttons -------------------------------------------------------
    QQC2.Label {
        visible: !root.patterns
        anchors.top: parent.top
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.margins: Kirigami.Units.gridUnit
        color: "white"
        text: i18n("The test patterns cannot be shown brighter than normal white here; the values can still be set.")
    }
    RowLayout {
        anchors.bottom: parent.bottom
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.margins: Kirigami.Units.gridUnit * 2
        spacing: Kirigami.Units.smallSpacing
        QQC2.Button {
            visible: root.step > 0
            text: i18n("Back")
            icon.name: "go-previous"
            onClicked: root.step -= 1
        }
        QQC2.Button {
            objectName: "next"
            visible: root.step < 2
            text: i18n("Next")
            icon.name: "go-next"
            onClicked: root.next()
        }
        QQC2.Button {
            objectName: "finish"
            visible: root.step === 2
            text: i18n("Done")
            icon.name: "dialog-ok-apply"
            onClicked: root.finish(forWindows.checked)
        }
        QQC2.Button {
            objectName: "cancel"
            text: i18n("Cancel")
            icon.name: "dialog-cancel"
            onClicked: root.cancel()
        }
    }
}
