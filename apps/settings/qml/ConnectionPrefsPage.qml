/*
    Own page "Connection preferences": what KDE's network preferences
    module sets for file transfers of KDE apps (KIO): marking files that
    are still being uploaded, FTP passive mode, and the time limits KIO
    reads for network folders and downloads. Kept in kioslaverc and
    kio_ftprc; running KIO workers re-read them at once.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import ReBreeze.Settings
import ReBreeze.Ui

OwnPage {
    id: page
    area: "network"
    title: i18n("Connection preferences")

    // the top group of the files ("<default>" in KConfig)
    function get(file, key, fallback) {
        Sys.revision;
        return Sys.read(file, "", key, fallback);
    }
    function set(file, key, value) {
        Sys.write(file, "", key, value);
        Sys.emitSignal("/KIO/Scheduler", "org.kde.KIO.Scheduler", "reparseSlaveConfiguration", [""]);
    }

    description: i18n("For file transfers of KDE apps, for example in network folders. Apps that are already open may need a restart.")

    SectionLabel { first: true; text: i18n("Uploads") }
    SwitchCard {
        iconName: "document-save"
        title: i18n("Mark files that are still being uploaded")
        subtitle: i18n("They end in “.part” until the transfer is complete (SFTP, SMB and others)")
        isOn: page.get("kioslaverc", "MarkPartial", true) === true
        onSwitched: on => page.set("kioslaverc", "MarkPartial", on)
    }
    SpinCard {
        enabled: page.get("kioslaverc", "MarkPartial", true) === true
        iconName: "edit-delete"
        title: i18n("Keep unfinished uploads from")
        subtitle: i18n("Smaller unfinished files are deleted")
        suffix: " " + i18nc("unit: bytes", "bytes")
        from: 0
        to: 100000000
        stepSize: 1000
        fieldWidth: Kirigami.Units.gridUnit * 10
        value: Number(page.get("kioslaverc", "MinimumKeepSize", 5000))
        onChanged: val => page.set("kioslaverc", "MinimumKeepSize", val)
    }

    SectionLabel { text: i18n("FTP") }
    SwitchCard {
        iconName: "network-connect"
        title: i18n("Passive mode (PASV)")
        subtitle: i18n("Needed behind most firewalls and routers")
        isOn: page.get("kio_ftprc", "DisablePassiveMode", false) !== true
        onSwitched: on => page.set("kio_ftprc", "DisablePassiveMode", !on)
    }
    SwitchCard {
        iconName: "document-save"
        title: i18n("Mark files that are still being uploaded over FTP")
        subtitle: i18n("They end in “.part” until the transfer is complete")
        isOn: page.get("kio_ftprc", "MarkPartial", true) === true
        onSwitched: on => page.set("kio_ftprc", "MarkPartial", on)
    }

    SectionLabel { text: i18n("Time limits") }
    Repeater {
        model: [
            ["ConnectTimeout", i18n("Connecting"), i18n("How long to wait for a server to answer"), 20, "network-connect"],
            ["ProxyConnectTimeout", i18n("Connecting to the proxy"), "", 10, "network-server"],
            ["ResponseTimeout", i18n("Answer from the server"), i18n("After a request was sent"), 600, "chronometer"],
            ["ReadTimeout", i18n("Receiving data"), i18n("Pause in a running transfer"), 15, "document-save"]
        ]
        delegate: SpinCard {
            required property var modelData
            iconName: modelData[4]
            title: modelData[1]
            subtitle: modelData[2]
            suffix: " s"
            from: 1
            to: 3600
            value: Number(page.get("kioslaverc", modelData[0], modelData[3]))
            onChanged: val => page.set("kioslaverc", modelData[0], val)
        }
    }
}
