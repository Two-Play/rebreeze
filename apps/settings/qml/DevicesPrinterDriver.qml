/*
    Choosing a printer driver (adding a printer and changing the driver
    of one): the recommended drivers for the device, IPP Everywhere
    (driverless, for most printers of the last years), any driver CUPS
    has by make and model, or a PPD file from the manufacturer. `ppd`
    holds the choice ("everywhere", a driver name or a file path).

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import ReBreeze.Settings
import ReBreeze.Ui

ColumnLayout {
    id: root
    // [{ppd, text, fit}] from DevicesPrinters.recommend
    property var recommended: []
    property string makeHint: ""
    readonly property string ppd: way === "recommended" ? recommendedChoice
                                 : way === "everywhere" ? "everywhere"
                                 : way === "list" ? listChoice
                                 : way === "file" ? fileChoice : ""
    property string way: recommended.length > 0 ? "recommended" : "everywhere"
    property string recommendedChoice: recommended.length > 0 ? recommended[0].ppd : ""
    property string listChoice: ""
    property string fileChoice: ""
    property string make: ""
    property string filter: ""
    spacing: 4
    Layout.fillWidth: true

    onRecommendedChanged: if (recommended.length > 0) { way = "recommended"; recommendedChoice = recommended[0].ppd; }

    function fitText(fit) {
        switch (fit) {
        case "exact-cmd": case "exact": return i18n("made for this printer");
        case "close": return i18n("for a similar printer");
        case "generic": return i18n("generic");
        default: return "";
        }
    }

    RadioCard {
        iconName: "printer"
        title: i18n("Driver")
        subtitle: i18n("IPP Everywhere works with most printers of the last years")
        model: {
            const out = [];
            if (root.recommended.length > 0) out.push({ text: i18n("Recommended"), value: "recommended" });
            out.push({ text: i18n("IPP Everywhere (no driver needed)"), value: "everywhere" });
            out.push({ text: i18n("Choose make and model"), value: "list" });
            out.push({ text: i18n("PPD file from the manufacturer"), value: "file" });
            return out;
        }
        value: root.way
        onActivated: v => root.way = v
    }
    ComboCard {
        visible: root.way === "recommended"
        title: i18n("Recommended driver")
        comboWidth: Kirigami.Units.gridUnit * 18
        model: root.recommended.map(d => ({ text: root.fitText(d.fit) ? d.text + " (" + root.fitText(d.fit) + ")" : d.text, value: d.ppd }))
        value: root.recommendedChoice
        onActivated: v => root.recommendedChoice = v
    }
    ColumnLayout {
        visible: root.way === "list"
        spacing: 4
        Layout.fillWidth: true
        readonly property var makes: root.way === "list" ? DevicesPrinters.makes() : []
        ComboCard {
            title: i18n("Make")
            comboWidth: Kirigami.Units.gridUnit * 18
            model: parent.makes.map(m => ({ text: m, value: m }))
            value: root.make
            onActivated: v => { root.make = v; root.listChoice = ""; }
            Component.onCompleted: if (root.make === "" && root.makeHint !== "") root.make = parent.makes.find(m => m.toLowerCase() === root.makeHint.toLowerCase()) || ""
        }
        TextCard {
            visible: root.make !== ""
            title: i18n("Filter models")
            placeholder: i18n("e.g. LaserJet 1020")
            onAccepted: t => root.filter = t
        }
        ComboCard {
            visible: root.make !== ""
            title: i18n("Model and driver")
            comboWidth: Kirigami.Units.gridUnit * 22
            model: {
                if (root.make === "") return [];
                const f = root.filter.toLowerCase();
                return DevicesPrinters.drivers().filter(d => d.make.toLowerCase() === root.make.toLowerCase() && (f === "" || d.text.toLowerCase().includes(f)))
                    .slice(0, 400).map(d => ({ text: d.text, value: d.ppd }));
            }
            value: root.listChoice
            onActivated: v => root.listChoice = v
        }
    }
    PathCard {
        visible: root.way === "file"
        title: i18n("PPD file")
        folder: false
        nameFilters: [i18n("Printer description files (*.ppd *.PPD *.ppd.gz)")]
        path: root.fileChoice
        onPicked: p => root.fileChoice = p
    }
}
