/*
    One printer or printer group (inner level of the Printers page,
    instead of KDE's printer settings and print queue windows): pause,
    accepting jobs, default, sharing, description and place, ink/toner,
    the defaults for paper and quality from its driver, connection and
    driver, maintenance, its print queue and removing it. Changes go
    through DevicesPrinters (cups-pk-helper, may ask for a password).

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
    property var printer: null
    property var printers: []
    property string defaultPrinter: ""
    property string stateText: ""
    spacing: 4
    Layout.fillWidth: true

    readonly property string name: printer ? printer.name : ""
    // the driver's choices, read when another printer is shown or a
    // default was changed
    property int optionsTick: 0
    readonly property var options: { optionsTick; return name !== "" && printer && !printer.isClass ? DevicesPrinters.options(name) : []; }
    Connections {
        target: DevicesPrinters
        function onDone(action, error) { if (action === "option" || action === "add") root.optionsTick++; }
    }
    // the options most people look for first
    readonly property var mainKeys: ["PageSize", "MediaType", "InputSlot", "Duplex", "ColorModel", "print-color-mode", "cupsPrintQuality", "Resolution", "OutputMode"]
    function markerText(m) {
        const kinds = { toner: i18n("Toner"), ink: i18n("Ink"), "ink-cartridge": i18n("Ink"), "toner-cartridge": i18n("Toner"), "waste-toner": i18n("Waste toner"), "waste-ink": i18n("Waste ink"), drum: i18n("Drum"), opc: i18n("Drum"), "fuser": i18n("Fuser") };
        return m.name || kinds[m.type] || m.type || i18n("Supply");
    }

    // ---- State --------------------------------------------------------
    SettingCard {
        iconName: root.printer && root.printer.isClass ? "printer-group" : "printer"
        title: root.printer ? (root.printer.description || root.printer.name) : ""
        subtitle: root.stateText + (root.printer && root.printer.stateReasons ? " · " + root.printer.stateReasons : "")
        chevron: false
        QQC2.Button {
            visible: !!root.printer
            text: root.printer && root.printer.state === "stopped" ? i18n("Resume") : i18n("Pause")
            icon.name: root.printer && root.printer.state === "stopped" ? "media-playback-start" : "media-playback-pause"
            onClicked: DevicesPrinters.setEnabled(root.name, root.printer.state === "stopped")
        }
    }
    SettingCard {
        iconName: root.name === root.defaultPrinter ? "checkmark" : "starred-symbolic"
        title: i18n("Default printer")
        subtitle: root.name === root.defaultPrinter ? i18n("Apps print here unless you choose another printer")
                                                    : i18n("Make this the printer apps choose first")
        chevron: false
        RowLayout {
            spacing: Kirigami.Units.smallSpacing
            QQC2.Button {
                visible: root.name !== root.defaultPrinter
                text: i18n("For me")
                onClicked: DevicesPrinters.makeDefault(root.name)
            }
            QQC2.Button {
                text: i18n("For all users")
                onClicked: DevicesPrinters.setSystemDefault(root.name)
            }
        }
    }
    SwitchCard {
        iconName: "document-new"
        title: i18n("Accept new documents")
        subtitle: i18n("When off, printing to it is refused")
        isOn: root.printer ? root.printer.accepting : false
        onSwitched: on => DevicesPrinters.setAccepting(root.name, on)
    }
    SwitchCard {
        visible: root.printer && !root.printer.temporary
        iconName: "network-workgroup"
        title: root.printer && root.printer.isClass ? i18n("Share this group") : i18n("Share this printer")
        subtitle: i18n("Other computers may print to it, if sharing is on for the print server")
        isOn: root.printer ? root.printer.shared : false
        onSwitched: on => DevicesPrinters.setShared(root.name, on)
    }
    TextCard {
        iconName: "documentinfo"
        title: i18n("Description")
        subtitle: i18n("The name people see")
        text: root.printer ? root.printer.description : ""
        onAccepted: t => DevicesPrinters.setDescription(root.name, t.trim())
    }
    TextCard {
        iconName: "mark-location"
        title: i18n("Location")
        subtitle: i18n("e.g. Office, 2nd floor")
        text: root.printer ? root.printer.location : ""
        onAccepted: t => DevicesPrinters.setLocation(root.name, t.trim())
    }

    // ---- Supplies -------------------------------------------------------
    SectionLabel { visible: root.printer && root.printer.markers.length > 0; text: i18n("Ink and toner") }
    Repeater {
        model: root.printer ? root.printer.markers : []
        delegate: SettingCard {
            required property var modelData
            iconName: modelData.level >= 0 && modelData.level <= modelData.low ? "data-warning" : "color-fill"
            title: root.markerText(modelData)
            subtitle: modelData.level < 0 ? i18n("Level unknown")
                    : modelData.level <= modelData.low ? i18n("%1 % · running low", modelData.level) : i18nc("supply level", "%1 %", modelData.level)
            chevron: false
            UsageBar {
                visible: modelData.level >= 0
                implicitWidth: Kirigami.Units.gridUnit * 10
                value: Math.max(0, modelData.level) / 100
                warn: modelData.level <= modelData.low
            }
        }
    }

    // ---- Printer group --------------------------------------------------
    SectionLabel { visible: root.printer && root.printer.isClass; text: i18n("Printers in this group") }
    Repeater {
        model: root.printer && root.printer.isClass ? root.printers.filter(p => !p.isClass) : []
        delegate: SwitchCard {
            required property var modelData
            iconName: "printer"
            title: modelData.description || modelData.name
            isOn: root.printer.members.includes(modelData.name)
            onSwitched: on => {
                const now = root.printer.members.filter(n => n !== modelData.name);
                if (on) now.push(modelData.name);
                if (now.length > 0) DevicesPrinters.setClassMembers(root.name, now);
            }
        }
    }

    // ---- Defaults from the driver ----------------------------------------
    SectionLabel { visible: root.options.length > 0; text: i18n("Defaults for printing") }
    QQC2.Label {
        visible: root.options.length > 0
        text: i18n("Used when an app does not choose otherwise.")
        color: Style.subText
        wrapMode: Text.Wrap
        Layout.fillWidth: true
    }
    component OptionCard: ComboCard {
        required property var modelData
        title: modelData.label
        comboWidth: Kirigami.Units.gridUnit * 13
        model: modelData.values.map(v => ({ text: v.text, value: v.value }))
        value: modelData.current
        onActivated: v => DevicesPrinters.setOption(root.name, modelData.key, v)
    }
    Repeater {
        model: root.options.filter(o => root.mainKeys.includes(o.key))
        delegate: OptionCard { iconName: "document-properties" }
    }
    ExpanderCard {
        id: moreOptions
        readonly property var others: root.options.filter(o => !root.mainKeys.includes(o.key))
        visible: others.length > 0
        iconName: "configure"
        title: i18n("More printing defaults")
        subtitle: i18np("1 more option of the driver", "%1 more options of the driver", others.length)
        Repeater {
            model: moreOptions.others
            delegate: OptionCard {}
        }
    }

    // ---- Connection and driver ---------------------------------------------
    SectionLabel { visible: root.printer && !root.printer.isClass; text: i18n("Connection and driver") }
    SettingCard {
        visible: root.printer && !root.printer.isClass
        iconName: "network-connect"
        title: i18n("Connection")
        subtitle: root.printer ? root.printer.uri : ""
        chevron: false
        QQC2.Button {
            text: i18n("Change…")
            onClicked: { uriField.text = uriLogin.load(root.printer.uri); uriDialog.open(); }
        }
    }
    SettingCard {
        visible: root.printer && !root.printer.isClass
        iconName: "printer"
        title: i18n("Driver")
        subtitle: root.printer ? root.printer.makeModel : ""
        chevron: false
        QQC2.Button {
            text: i18n("Change…")
            onClicked: { driverLogin.load(root.printer.uri); driverDialog.open(); }
        }
    }
    // network printers have their own web page (ink, network, sleep …)
    SettingCard {
        readonly property string host: {
            const m = root.printer && !root.printer.isClass ? /^(?:ipp|ipps|http|https|socket|lpd):\/\/(?:[^@\/]*@)?(\[[0-9A-Fa-f:.%]+\]|[^\/:?]+)/.exec(root.printer.uri) : null;
            return m && m[1] !== "localhost" ? m[1] : "";
        }
        visible: host !== ""
        iconName: "internet-services"
        title: i18n("Printer's web page")
        subtitle: i18n("Settings the printer itself offers, in the web browser")
        onClicked: Qt.openUrlExternally("http://" + host + "/")
    }

    // ---- Maintenance ------------------------------------------------------
    SectionLabel { text: i18n("Maintenance") }
    // what came of a test page or a command: told when CUPS answers
    property string maintenanceError: ""
    property bool maintenanceAsked: false
    property bool maintenanceOk: false
    Connections {
        target: DevicesPrinters
        function onDone(action, error) {
            if (!root.maintenanceAsked) return;
            root.maintenanceError = error;
            root.maintenanceOk = error === "";
            root.maintenanceAsked = false;
        }
    }
    Notice {
        objectName: "maintenanceOk"
        visible: root.maintenanceOk
        Layout.fillWidth: true
        type: "positive"
        text: i18n("The printer accepted the job.")
    }
    Notice {
        visible: root.maintenanceError !== ""
        Layout.fillWidth: true
        type: "error"
        text: i18n("That did not work: %1", root.maintenanceError)
    }
    SettingCard {
        iconName: "document-print"
        title: i18n("Print a test page")
        onClicked: { root.maintenanceError = ""; root.maintenanceOk = false; root.maintenanceAsked = true; DevicesPrinters.printTestPage(root.name); }
    }
    SettingCard {
        visible: root.printer && root.printer.commands.includes("Clean")
        iconName: "edit-clear"
        title: i18n("Clean the print heads")
        onClicked: { root.maintenanceError = ""; root.maintenanceOk = false; root.maintenanceAsked = true; DevicesPrinters.printerCommand(root.name, "Clean all"); }
    }
    SettingCard {
        visible: root.printer && root.printer.commands.includes("PrintSelfTestPage")
        iconName: "document-print-preview"
        title: i18n("Print the printer's own test page")
        onClicked: { root.maintenanceError = ""; root.maintenanceOk = false; root.maintenanceAsked = true; DevicesPrinters.printerCommand(root.name, "PrintSelfTestPage"); }
    }

    // ---- Queue ------------------------------------------------------------
    DevicesPrinterJobs {
        printer: root.name
        active: root.visible && root.name !== ""
    }

    SettingCard {
        Layout.topMargin: Kirigami.Units.largeSpacing
        iconName: "edit-delete"
        title: root.printer && root.printer.isClass ? i18n("Remove this group") : i18n("Remove this printer")
        onClicked: removeDialog.open()
    }

    FormDialog {
        id: uriDialog
        title: i18n("Connection")
        acceptText: i18n("Save")
        contentWidth: Kirigami.Units.gridUnit * 28
        acceptEnabled: /^[a-z][a-z0-9+.-]*:/.test(uriField.text.trim())
        onAccepted: {
            const uri = uriLogin.apply(uriField.text.trim());
            // CUPS does not show a stored password: unchanged means unchanged
            if (uri !== root.printer.uri) DevicesPrinters.setDevice(root.name, uri);
        }
        QQC2.Label { text: i18n("Address (URI), e.g. ipp://192.168.1.20/ipp/print or socket://192.168.1.20:9100"); wrapMode: Text.Wrap; Layout.fillWidth: true }
        QQC2.TextField { id: uriField; Layout.fillWidth: true; Accessible.name: i18n("Address") }
        DevicesPrinterLogin {
            id: uriLogin
            uri: uriField.text
        }
    }
    FormDialog {
        id: driverDialog
        title: i18n("Driver")
        acceptText: i18n("Save")
        contentWidth: Kirigami.Units.gridUnit * 30
        acceptEnabled: picker.ppd !== ""
        // adding again sets the address too: a login in it has to stay
        onAccepted: DevicesPrinters.addPrinter(root.name, driverLogin.hadUser ? driverLogin.apply(root.printer.uri.replace(/\/\/[^@\/]*@/, "//")) : root.printer.uri,
                                               picker.ppd, root.printer.description, root.printer.location)
        DevicesPrinterDriver {
            id: picker
            makeHint: root.printer && root.printer.makeModel ? root.printer.makeModel.split(" ")[0] : ""
        }
        DevicesPrinterLogin {
            id: driverLogin
            uri: root.printer ? root.printer.uri : ""
            visible: hadUser
        }
    }
    FormDialog {
        id: removeDialog
        title: root.printer && root.printer.isClass ? i18n("Remove group?") : i18n("Remove printer?")
        acceptText: i18n("Remove")
        acceptIcon: "edit-delete"
        destructive: true
        QQC2.Label {
            textFormat: Text.PlainText
            text: root.printer ? i18n("“%1” will be removed from this computer, with the documents waiting for it.", root.printer.description || root.name) : ""
            wrapMode: Text.Wrap
            Layout.fillWidth: true
        }
        onAccepted: DevicesPrinters.remove(root.name, root.printer.isClass)
    }
}
