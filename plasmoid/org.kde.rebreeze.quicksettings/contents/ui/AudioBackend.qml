/*
    Volume of the default output (plasma-pa).
    SPDX-License-Identifier: LGPL-2.1-or-later
*/
import QtQuick
import org.kde.plasma.private.volume

Item {
    readonly property var sink: PreferredDevice.sink
    readonly property real normal: 65536   // PA_VOLUME_NORM
    readonly property int percent: sink ? Math.round(sink.volume / normal * 100) : 0
    readonly property bool muted: !sink || sink.muted
    readonly property string icon: AudioIcon.forVolume(percent, muted, "audio-volume")
    readonly property string name: sink ? sink.description : ""
    readonly property alias sinks: sinkModel

    SinkModel { id: sinkModel }

    function setPercent(p) {
        if (!sink)
            return;
        p = Math.max(0, Math.min(100, Math.round(p)));
        sink.volume = p / 100 * normal;
        if (sink.muted && p > 0)
            sink.muted = false;
    }
    function toggleMute() {
        if (sink)
            sink.muted = !sink.muted;
    }
    function deviceIcon(pulseObject) {
        const ff = pulseObject && pulseObject.formFactor ? AudioIcon.forFormFactor(pulseObject.formFactor) : "";
        return (ff || "audio-card") + "-symbolic";
    }
}
