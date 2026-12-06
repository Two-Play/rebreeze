/*
    Own page "Audio CDs": everything of KDE's audio CD module (reading,
    file and folder names, the encoders MP3, Ogg Vorbis, Opus and FLAC)
    and of the CDDB module (looking up track names online). Kept in the
    same files: kcmaudiocdrc, kcmaudiocd_encoder_*_rc and kcmcddbrc; the
    audiocd KIO worker reads them on each use.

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
    area: "devices"
    title: i18n("Audio CDs")

    // "" = the page; "mp3", "vorbis", "opus", "flac" = one encoder
    property string level: ""
    readonly property var levelTitles: ({ mp3: i18n("MP3"), vorbis: i18n("Ogg Vorbis"), opus: i18n("Opus"), flac: i18n("FLAC") })
    trail: level !== "" ? [levelTitles[level]] : []
    function goToLevel(index) { if (index === 0) level = ""; }
    onLevelChanged: contentItem.contentY = 0

    function get(file, group, key, fallback) {
        Sys.revision;
        return Sys.read(file, group, key, fallback);
    }
    readonly property string rc: "kcmaudiocdrc"
    readonly property string lame: "kcmaudiocd_encoder_lame_rc"
    readonly property string vorbis: "kcmaudiocd_encoder_vorbis_rc"
    readonly property string opus: "kcmaudiocd_encoder_opus_rc"
    readonly property string flac: "kcmaudiocd_encoder_flac_rc"
    readonly property string cddb: "kcmcddbrc"
    function mp3(key, fallback) { return get(lame, "Lame", key, fallback); }
    function setMp3(key, value) { Sys.write(lame, "Lame", key, value); }
    function ogg(key, fallback) { return get(vorbis, "Vorbis", key, fallback); }
    function setOgg(key, value) { Sys.write(vorbis, "Vorbis", key, value); }
    // the Opus encoder keeps its group name "Vorbis" (as in its kcfg file)
    function ops(key, fallback) { return get(opus, "Vorbis", key, fallback); }
    function setOps(key, value) { Sys.write(opus, "Vorbis", key, value); }
    function bool(v) { return v === true || v === "true"; }
    // answer of the CDDB "sites" command: "210 …", then one line per
    // server "host protocol port address latitude longitude description",
    // ending with "."
    function parseSites(status, text) {
        if (status !== 200)
            return { sites: [], error: status === 0 ? i18n("no connection") : i18n("HTTP error %1", status) };
        const lines = String(text).split(/\r?\n/);
        if (!/^21[0-9]/.test(lines[0] || ""))
            return { sites: [], error: (lines[0] || "").trim() || i18n("empty answer") };
        const sites = [];
        for (let i = 1; i < lines.length; ++i) {
            const l = lines[i].trim();
            if (l === "." || l === "")
                continue;
            const f = l.split(/\s+/);
            if (f.length < 3)
                continue;
            const http = f[1].toLowerCase() === "http";
            if (!http && f[1].toLowerCase() !== "cddbp")
                continue;
            sites.push({ host: f[0], http: http, port: Number(f[2]) || (http ? 80 : 8880), description: f.slice(6).join(" ") });
        }
        return { sites: sites, error: "" };
    }

    // bitrates the encoders know, by index
    readonly property var mp3Rates: [32, 40, 48, 56, 64, 80, 96, 112, 128, 160, 192, 224, 256, 320]
    readonly property var vorbisRates: [32, 40, 48, 56, 64, 80, 96, 112, 128, 160, 192, 224, 256, 350]
    readonly property var vorbisNominal: [128, 160, 192, 256, 350]
    readonly property var opusRates: [12, 24, 48, 64, 80, 96, 128, 160, 192, 256]
    function rateModel(rates) { return rates.map((r, i) => ({ value: i, text: i18n("%1 kbit/s", r) })); }

    // the example of the name replacement
    readonly property string example: "Cool artist - example audio file.wav"
    readonly property string exampleOut: {
        const s = String(get(rc, "FileName", "regexp_search", ""));
        if (s === "") return example;
        try {
            return example.replace(new RegExp(s, "g"), String(get(rc, "FileName", "regexp_replace", "")));
        } catch (e) {
            return i18n("Not a valid regular expression");
        }
    }

    // ---- The page itself ----------------------------------------------
    ColumnLayout {
        visible: page.level === ""
        spacing: 4
        Layout.fillWidth: true

        SectionLabel { first: true; text: i18n("Reading") }
        ExpanderCard {
            iconName: "tools-check-spelling"
            title: i18n("Correct reading errors")
            subtitle: i18n("Helps with scratched CDs; can be slow")
            switchable: true
            isOn: !page.bool(page.get(page.rc, "CDDA", "disable_paranoia", false))
            onSwitched: on => Sys.write(page.rc, "CDDA", "disable_paranoia", !on)
            SwitchCard {
                enabled: !page.bool(page.get(page.rc, "CDDA", "disable_paranoia", false))
                title: i18n("Skip parts that cannot be read")
                subtitle: i18n("Otherwise it keeps trying")
                isOn: !page.bool(page.get(page.rc, "CDDA", "never_skip", true))
                onSwitched: on => Sys.write(page.rc, "CDDA", "never_skip", !on)
            }
        }
        ComboCard {
            iconName: "speedometer"
            title: i18n("Priority of the encoder")
            subtitle: i18n("Lower leaves more power to other apps")
            model: [
                { value: 19, text: i18n("Lowest") },
                { value: 10, text: i18n("Low") },
                { value: 0, text: i18n("Normal") },
                { value: -10, text: i18n("High") },
                { value: -20, text: i18n("Highest") }
            ]
            value: {
                const n = Number(page.get(page.rc, "CDDA", "niceLevel", 0));
                return n >= 15 ? 19 : n >= 5 ? 10 : n > -5 ? 0 : n > -15 ? -10 : -20;
            }
            onActivated: val => Sys.write(page.rc, "CDDA", "niceLevel", val)
        }

        SectionLabel { text: i18n("Names") }
        QQC2.Label {
            text: i18n("Placeholders: %{title}, %{trackartist}, %{number}, %{albumtitle}, %{albumartist}, %{genre}, %{year}")
            color: Style.subText
            wrapMode: Text.Wrap
            Layout.fillWidth: true
            Layout.leftMargin: Kirigami.Units.smallSpacing
        }
        TextCard {
            iconName: "audio-x-generic"
            title: i18n("File name")
            subtitle: i18n("Without the extension")
            fieldWidth: Kirigami.Units.gridUnit * 16
            text: String(page.get(page.rc, "FileName", "file_name_template", "%{number} - %{trackartist} - %{title}"))
            onAccepted: t => Sys.write(page.rc, "FileName", "file_name_template", t)
        }
        TextCard {
            iconName: "folder-music"
            title: i18n("Album name")
            subtitle: i18n("The folder of the album")
            fieldWidth: Kirigami.Units.gridUnit * 16
            text: String(page.get(page.rc, "FileName", "album_name_template", "%{albumartist} - %{albumtitle}"))
            onAccepted: t => Sys.write(page.rc, "FileName", "album_name_template", t)
        }
        ExpanderCard {
            iconName: "folder"
            title: i18n("Place files in subfolders")
            subtitle: i18n("Relative to the encoder's folder, / makes subfolders")
            switchable: true
            isOn: page.bool(page.get(page.rc, "FileName", "show_file_location", false))
            onSwitched: on => Sys.write(page.rc, "FileName", "show_file_location", on)
            TextCard {
                title: i18n("Location")
                fieldWidth: Kirigami.Units.gridUnit * 16
                placeholder: "%{albumartist}/%{albumtitle}"
                text: String(page.get(page.rc, "FileName", "file_location_template", ""))
                onAccepted: t => Sys.write(page.rc, "FileName", "file_location_template", t)
            }
        }
        ExpanderCard {
            iconName: "edit-find-replace"
            title: i18n("Replace in all names")
            subtitle: i18n("A regular expression, for example spaces by underscores")
            TextCard {
                title: i18n("Find")
                placeholder: " "
                text: String(page.get(page.rc, "FileName", "regexp_search", ""))
                onAccepted: t => Sys.write(page.rc, "FileName", "regexp_search", t)
            }
            TextCard {
                title: i18n("Replace with")
                placeholder: "_"
                text: String(page.get(page.rc, "FileName", "regexp_replace", ""))
                onAccepted: t => Sys.write(page.rc, "FileName", "regexp_replace", t)
            }
            SettingCard {
                title: i18n("Example")
                subtitle: page.example + "  →  " + page.exampleOut
                chevron: false
            }
        }

        SectionLabel { text: i18n("Encoders") }
        Repeater {
            model: [
                ["mp3", i18n("MP3"), "audio-mpeg"],
                ["vorbis", i18n("Ogg Vorbis"), "audio-x-vorbis+ogg"],
                ["opus", i18n("Opus"), "audio-x-opus+ogg"],
                ["flac", i18n("FLAC"), "audio-x-flac"]
            ]
            delegate: SettingCard {
                required property var modelData
                iconName: modelData[2]
                maskIcon: false
                title: modelData[1]
                subtitle: modelData[0] === "flac" ? i18n("Lossless") : i18n("Quality and bitrate")
                onClicked: page.level = modelData[0]
            }
        }

        SectionLabel { text: i18n("Track names (CDDB)") }
        SwitchCard {
            iconName: "musicbrainz"
            title: i18n("Look up on MusicBrainz")
            isOn: page.bool(page.get(page.cddb, "Lookup", "MusicBrainzLookupEnabled", true))
            onSwitched: on => Sys.write(page.cddb, "Lookup", "MusicBrainzLookupEnabled", on)
        }
        ExpanderCard {
            iconName: "network-server"
            title: i18n("Look up on a freedb server")
            subtitle: String(page.get(page.cddb, "Lookup", "hostname", "gnudb.gnudb.org"))
            switchable: true
            isOn: page.bool(page.get(page.cddb, "Lookup", "FreedbLookupEnabled", true))
            onSwitched: on => Sys.write(page.cddb, "Lookup", "FreedbLookupEnabled", on)
            TextCard {
                title: i18n("Server")
                text: String(page.get(page.cddb, "Lookup", "hostname", "gnudb.gnudb.org"))
                onAccepted: t => Sys.write(page.cddb, "Lookup", "hostname", t.trim())
            }
            SpinCard {
                title: i18n("Port")
                from: 1
                to: 65535
                value: Number(page.get(page.cddb, "Lookup", "port", 80))
                onChanged: val => Sys.write(page.cddb, "Lookup", "port", val)
            }
            ComboCard {
                title: i18n("Transport")
                model: [{ value: "CDDBP", text: i18n("CDDB protocol") }, { value: "HTTP", text: i18n("HTTP") }]
                value: String(page.get(page.cddb, "Lookup", "FreedbLookupTransport", "HTTP"))
                onActivated: val => {
                    Sys.write(page.cddb, "Lookup", "FreedbLookupTransport", val);
                    // the usual port of each
                    Sys.write(page.cddb, "Lookup", "port", val === "HTTP" ? 80 : 8880);
                }
            }
            SettingCard {
                id: mirrors
                nested: true
                title: i18n("Servers to choose from")
                subtitle: mirrors.state === "loading" ? i18n("Loading the list…")
                        : mirrors.state === "error" ? i18n("The list could not be loaded: %1", mirrors.error)
                        : mirrors.state === "done" ? i18np("%1 server", "%1 servers", mirrors.sites.length)
                        : i18n("The list of servers of the freedb network")
                chevron: false
                // "", "loading", "done", "error"
                property string state: ""
                property string error: ""
                property var sites: []
                // the list the module asked for: the "sites" command of
                // the CDDB protocol, over HTTP at gnudb.gnudb.org
                function load(url) {
                    mirrors.state = "loading";
                    const xhr = new XMLHttpRequest();
                    xhr.onreadystatechange = () => {
                        if (xhr.readyState !== XMLHttpRequest.DONE)
                            return;
                        const r = page.parseSites(xhr.status, xhr.responseText);
                        mirrors.sites = r.sites;
                        mirrors.error = r.error;
                        mirrors.state = r.error === "" ? "done" : "error";
                    };
                    xhr.open("GET", url || "http://gnudb.gnudb.org/~cddb/cddb.cgi?cmd=sites&hello=anonymous+localhost+ReBreeze+1.0&proto=6");
                    xhr.send();
                }
                QQC2.Button {
                    text: mirrors.state === "done" || mirrors.state === "error" ? i18n("Reload") : i18n("Load list")
                    icon.name: "view-refresh"
                    enabled: mirrors.state !== "loading"
                    onClicked: mirrors.load()
                }
            }
            Repeater {
                model: mirrors.sites
                delegate: SettingCard {
                    id: site
                    required property var modelData
                    nested: true
                    chevron: false
                    iconName: modelData.http ? "internet-services" : "network-server"
                    title: modelData.host + ":" + modelData.port
                    subtitle: (modelData.http ? i18n("HTTP") : i18n("CDDB protocol")) + (modelData.description !== "" ? " · " + modelData.description : "")
                    readonly property bool current: String(page.get(page.cddb, "Lookup", "hostname", "gnudb.gnudb.org")) === modelData.host
                            && Number(page.get(page.cddb, "Lookup", "port", 80)) === modelData.port
                            && String(page.get(page.cddb, "Lookup", "FreedbLookupTransport", "HTTP")) === (modelData.http ? "HTTP" : "CDDBP")
                    QQC2.Button {
                        text: site.current ? i18n("In use") : i18n("Use")
                        enabled: !site.current
                        onClicked: {
                            Sys.write(page.cddb, "Lookup", "hostname", modelData.host);
                            Sys.write(page.cddb, "Lookup", "port", modelData.port);
                            Sys.write(page.cddb, "Lookup", "FreedbLookupTransport", modelData.http ? "HTTP" : "CDDBP");
                        }
                    }
                }
            }
        }
        ExpanderCard {
            iconName: "folder-download"
            title: i18n("Keep found names on this computer")
            subtitle: i18n("Asked first, before looking online")
            switchable: true
            isOn: page.bool(page.get(page.cddb, "Lookup", "CacheLookupEnabled", true))
            onSwitched: on => Sys.write(page.cddb, "Lookup", "CacheLookupEnabled", on)
            TextCard {
                title: i18n("Folders")
                subtitle: i18n("Separated by commas")
                fieldWidth: Kirigami.Units.gridUnit * 16
                text: { const v = page.get(page.cddb, "Lookup", "cacheLocations", Sys.homePath() + "/.cddb/"); return Array.isArray(v) ? v.join(",") : String(v); }
                onAccepted: t => Sys.write(page.cddb, "Lookup", "cacheLocations", t.split(",").map(x => x.trim()).filter(x => x !== ""))
            }
        }
        ExpanderCard {
            iconName: "mail-send"
            title: i18n("Sending corrections")
            subtitle: i18n("Server and address for submitting track names")
            TextCard {
                title: i18n("Your email address")
                text: String(page.get(page.cddb, "Submit", "emailAddress", ""))
                onAccepted: t => Sys.write(page.cddb, "Submit", "emailAddress", t.trim())
            }
            TextCard {
                title: i18n("Server")
                text: String(page.get(page.cddb, "Submit", "httpSubmitServer", "gnudb.gnudb.org"))
                onAccepted: t => Sys.write(page.cddb, "Submit", "httpSubmitServer", t.trim())
            }
            SpinCard {
                title: i18n("Port")
                from: 1
                to: 65535
                value: Number(page.get(page.cddb, "Submit", "httpSubmitPort", 80))
                onChanged: val => Sys.write(page.cddb, "Submit", "httpSubmitPort", val)
            }
        }
    }

    // ---- MP3 -------------------------------------------------------------
    ColumnLayout {
        visible: page.level === "mp3"
        spacing: 4
        Layout.fillWidth: true

        RadioCard {
            iconName: "audio-mpeg"
            title: i18n("Bitrate")
            model: [{ value: "vbr", text: i18n("Variable (better for the size)") }, { value: "cbr", text: i18n("Constant") }]
            value: page.bool(page.mp3("bitrate_constant", false)) ? "cbr" : "vbr"
            onActivated: val => { page.setMp3("bitrate_constant", val === "cbr"); page.setMp3("bitrate_variable", val === "vbr"); }
        }
        ComboCard {
            visible: page.bool(page.mp3("bitrate_constant", false))
            iconName: "speedometer"
            title: i18n("Constant bitrate")
            model: page.rateModel(page.mp3Rates)
            value: Number(page.mp3("cbr_bitrate", 10))
            onActivated: val => page.setMp3("cbr_bitrate", val)
        }
        ColumnLayout {
            visible: !page.bool(page.mp3("bitrate_constant", false))
            spacing: 4
            Layout.fillWidth: true
            SliderCard {
                iconName: "speedometer"
                title: i18n("Quality")
                from: -9
                to: 0
                value: Number(page.mp3("quality", -2))
                valueText: i18n("V%1", Math.abs(Math.round(value)))
                fromText: i18n("Smaller")
                toText: i18n("Better")
                onChanged: val => page.setMp3("quality", Math.round(val))
            }
            ExpanderCard {
                iconName: "arrow-down"
                title: i18n("Minimal bitrate")
                switchable: true
                isOn: page.bool(page.mp3("vbr_min_br", false))
                onSwitched: on => page.setMp3("vbr_min_br", on)
                ComboCard {
                    title: i18n("Bitrate")
                    model: page.rateModel(page.mp3Rates)
                    value: Math.min(13, Number(page.mp3("vbr_min_brate", 0)))
                    onActivated: val => page.setMp3("vbr_min_brate", val)
                }
                SwitchCard {
                    title: i18n("Strictly, also for silence")
                    isOn: page.bool(page.mp3("vbr_min_hard", false))
                    onSwitched: on => page.setMp3("vbr_min_hard", on)
                }
            }
            ExpanderCard {
                iconName: "arrow-up"
                title: i18n("Maximal bitrate")
                switchable: true
                isOn: page.bool(page.mp3("vbr_max_br", false))
                onSwitched: on => page.setMp3("vbr_max_br", on)
                ComboCard {
                    title: i18n("Bitrate")
                    model: page.rateModel(page.mp3Rates)
                    value: Number(page.mp3("vbr_max_brate", 13))
                    onActivated: val => page.setMp3("vbr_max_brate", val)
                }
            }
            ExpanderCard {
                iconName: "format-justify-center"
                title: i18n("Average bitrate")
                switchable: true
                isOn: page.bool(page.mp3("vbr_average_br", false))
                onSwitched: on => page.setMp3("vbr_average_br", on)
                ComboCard {
                    title: i18n("Bitrate")
                    model: page.rateModel(page.mp3Rates)
                    value: Number(page.mp3("vbr_mean_brate", 10))
                    onActivated: val => page.setMp3("vbr_mean_brate", val)
                }
            }
            SwitchCard {
                iconName: "tag"
                title: i18n("Write a Xing VBR header")
                subtitle: i18n("Lets players show the right length")
                isOn: page.bool(page.mp3("vbr_xing_tag", true))
                onSwitched: on => page.setMp3("vbr_xing_tag", on)
            }
        }
        ComboCard {
            iconName: "audio-speakers-symbolic"
            title: i18n("Channels")
            model: [
                { value: 0, text: i18n("Stereo") },
                { value: 1, text: i18n("Joint stereo") },
                { value: 2, text: i18n("Dual channel") },
                { value: 3, text: i18n("Mono") }
            ]
            value: Number(page.mp3("stereo", 0))
            onActivated: val => page.setMp3("stereo", val)
        }
        SectionLabel { text: i18n("Tags and flags") }
        SwitchCard {
            iconName: "tag"
            title: i18n("Add track information (ID3 tag)")
            isOn: page.bool(page.mp3("id3_tag", true))
            onSwitched: on => page.setMp3("id3_tag", on)
        }
        SwitchCard {
            iconName: "license"
            title: i18n("Mark as copyrighted")
            isOn: page.bool(page.mp3("copyright", false))
            onSwitched: on => page.setMp3("copyright", on)
        }
        SwitchCard {
            iconName: "media-optical-audio"
            title: i18n("Mark as original")
            isOn: page.bool(page.mp3("original", true))
            onSwitched: on => page.setMp3("original", on)
        }
        SwitchCard {
            iconName: "document-properties"
            title: i18n("Strict ISO format")
            isOn: page.bool(page.mp3("iso", false))
            onSwitched: on => page.setMp3("iso", on)
        }
        SwitchCard {
            iconName: "security-medium"
            title: i18n("Error protection (CRC)")
            isOn: page.bool(page.mp3("crc", false))
            onSwitched: on => page.setMp3("crc", on)
        }
        SectionLabel { text: i18n("Filters") }
        ExpanderCard {
            iconName: "view-filter"
            title: i18n("Lowpass filter")
            subtitle: i18n("Cuts frequencies above")
            switchable: true
            isOn: page.bool(page.mp3("enable_lowpass", false))
            onSwitched: on => page.setMp3("enable_lowpass", on)
            SpinCard {
                title: i18n("Above")
                suffix: " Hz"
                from: 0
                to: 48000
                stepSize: 100
                value: Number(page.mp3("lowfilterfreq", 18000))
                onChanged: val => page.setMp3("lowfilterfreq", val)
            }
            SwitchCard {
                title: i18n("Own filter width")
                isOn: page.bool(page.mp3("set_lpf_width", false))
                onSwitched: on => page.setMp3("set_lpf_width", on)
            }
            SpinCard {
                enabled: page.bool(page.mp3("set_lpf_width", false))
                title: i18n("Width")
                suffix: " Hz"
                from: 0
                to: 48000
                stepSize: 100
                value: Number(page.mp3("lowfilterwidth", 900))
                onChanged: val => page.setMp3("lowfilterwidth", val)
            }
        }
        ExpanderCard {
            iconName: "view-filter"
            title: i18n("Highpass filter")
            subtitle: i18n("Cuts frequencies below")
            switchable: true
            isOn: page.bool(page.mp3("enable_highpass", false))
            onSwitched: on => page.setMp3("enable_highpass", on)
            SpinCard {
                title: i18n("Below")
                suffix: " Hz"
                from: 0
                to: 48000
                stepSize: 10
                value: Number(page.mp3("highfilterfreq", 0))
                onChanged: val => page.setMp3("highfilterfreq", val)
            }
            SwitchCard {
                title: i18n("Own filter width")
                isOn: page.bool(page.mp3("set_hpf_width", false))
                onSwitched: on => page.setMp3("set_hpf_width", on)
            }
            SpinCard {
                enabled: page.bool(page.mp3("set_hpf_width", false))
                title: i18n("Width")
                suffix: " Hz"
                from: 0
                to: 48000
                stepSize: 10
                value: Number(page.mp3("highfilterwidth", 0))
                onChanged: val => page.setMp3("highfilterwidth", val)
            }
        }
        SwitchCard {
            iconName: "exchange-positions"
            title: i18n("Swap the byte order")
            subtitle: i18n("For audio data in the other byte order; rarely needed")
            isOn: page.bool(page.mp3("byte_swap", false))
            onSwitched: on => page.setMp3("byte_swap", on)
        }
    }

    // ---- Ogg Vorbis --------------------------------------------------------
    ColumnLayout {
        visible: page.level === "vorbis"
        spacing: 4
        Layout.fillWidth: true

        RadioCard {
            iconName: "audio-x-vorbis+ogg"
            title: i18n("Encoding")
            model: [{ value: 0, text: i18n("By quality") }, { value: 1, text: i18n("By bitrate") }]
            value: Number(page.ogg("vorbis_enc_method", 0))
            onActivated: val => page.setOgg("vorbis_enc_method", val)
        }
        SliderCard {
            visible: Number(page.ogg("vorbis_enc_method", 0)) === 0
            iconName: "speedometer"
            title: i18n("Quality")
            from: 0
            to: 10
            stepSize: 0.5
            value: Number(page.ogg("vorbis_quality", 3))
            valueText: Number(value).toLocaleString(Qt.locale(), "f", 1)
            fromText: i18n("Smaller")
            toText: i18n("Better")
            onChanged: val => page.setOgg("vorbis_quality", val)
        }
        ColumnLayout {
            visible: Number(page.ogg("vorbis_enc_method", 0)) === 1
            spacing: 4
            Layout.fillWidth: true
            Repeater {
                model: [
                    ["set_vorbis_min_br", "vorbis_min_br", i18n("Minimal bitrate"), 1, page.vorbisRates, false],
                    ["set_vorbis_nominal_br", "vorbis_nominal_br", i18n("Average bitrate"), 3, page.vorbisNominal, true],
                    ["set_vorbis_max_br", "vorbis_max_br", i18n("Maximal bitrate"), 13, page.vorbisRates, false]
                ]
                delegate: ExpanderCard {
                    id: rate
                    required property var modelData
                    iconName: "speedometer"
                    title: modelData[2]
                    switchable: true
                    isOn: page.bool(page.ogg(modelData[0], modelData[5]))
                    onSwitched: on => page.setOgg(rate.modelData[0], on)
                    ComboCard {
                        title: i18n("Bitrate")
                        model: page.rateModel(rate.modelData[4])
                        value: Number(page.ogg(rate.modelData[1], rate.modelData[3]))
                        onActivated: val => page.setOgg(rate.modelData[1], val)
                    }
                }
            }
        }
        SwitchCard {
            iconName: "tag"
            title: i18n("Add track information")
            isOn: page.bool(page.ogg("vorbis_comments", true))
            onSwitched: on => page.setOgg("vorbis_comments", on)
        }
    }

    // ---- Opus --------------------------------------------------------------
    ColumnLayout {
        visible: page.level === "opus"
        spacing: 4
        Layout.fillWidth: true

        RadioCard {
            iconName: "audio-x-opus+ogg"
            title: i18n("Bitrate")
            model: [
                { value: "vbr", text: i18n("Variable") },
                { value: "cvbr", text: i18n("Constrained variable") },
                { value: "cbr", text: i18n("Constant") }
            ]
            value: page.bool(page.ops("set_opus_cbr", false)) ? "cbr" : page.bool(page.ops("set_opus_cvbr", false)) ? "cvbr" : "vbr"
            onActivated: val => {
                page.setOps("set_opus_vbr", val === "vbr");
                page.setOps("set_opus_cvbr", val === "cvbr");
                page.setOps("set_opus_cbr", val === "cbr");
            }
        }
        ComboCard {
            readonly property string mode: page.bool(page.ops("set_opus_cbr", false)) ? "cbr" : page.bool(page.ops("set_opus_cvbr", false)) ? "cvbr" : "vbr"
            iconName: "speedometer"
            title: i18n("Bitrate")
            model: page.rateModel(page.opusRates)
            value: Number(page.ops("opus_" + mode, 6))
            onActivated: val => page.setOps("opus_" + mode, val)
        }
        ExpanderCard {
            iconName: "cpu"
            title: i18n("Own complexity")
            subtitle: i18n("Higher is better but slower")
            switchable: true
            isOn: page.bool(page.ops("opus_enc_complexity", true))
            onSwitched: on => page.setOps("opus_enc_complexity", on)
            SliderCard {
                title: i18n("Complexity")
                from: 0
                to: 10
                value: Number(page.ops("opus_complexity", 10))
                valueText: String(Math.round(value))
                onChanged: val => page.setOps("opus_complexity", Math.round(val))
            }
        }
        SwitchCard {
            iconName: "tag"
            title: i18n("Add track information")
            isOn: page.bool(page.ops("opus_comments", true))
            onSwitched: on => page.setOps("opus_comments", on)
        }
    }

    // ---- FLAC --------------------------------------------------------------
    ColumnLayout {
        visible: page.level === "flac"
        spacing: 4
        Layout.fillWidth: true

        SliderCard {
            iconName: "archive-insert"
            title: i18n("Compression")
            subtitle: i18n("Always lossless; higher is smaller but slower")
            from: 0
            to: 8
            value: Number(page.get(page.flac, "Flac", "flac_compression_level", 5))
            valueText: String(Math.round(value))
            fromText: i18n("Faster")
            toText: i18n("Smaller")
            onChanged: val => Sys.write(page.flac, "Flac", "flac_compression_level", Math.round(val))
        }
    }
}
