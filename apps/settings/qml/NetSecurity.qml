/*
    Security of a connection in the network editor: for Wi-Fi the kind
    (none, WEP, WPA/WPA2/WPA3 personal or enterprise, OWE) with its
    password, for Ethernet optional 802.1X sign-in; enterprise sign-in
    (EAP: TLS, PEAP, TTLS, PWD, FAST, LEAP, MD5) with identity,
    certificates and inner authentication.

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import ReBreeze.Ui

ColumnLayout {
    id: sec
    property var editor
    property bool wifi: true
    spacing: 4
    Layout.fillWidth: true

    readonly property string ws: "802-11-wireless-security"
    readonly property string dot1x: "802-1x"
    function v(setting, key, fallback) { return editor.v(setting, key, fallback); }

    // the kind of Wi-Fi security from key-mgmt (and auth-alg for LEAP)
    readonly property string kind: {
        if (!editor.has(ws)) return "none";
        const km = v(ws, "key-mgmt", "none");
        if (km === "none") return "wep";
        if (km === "ieee8021x") return v(ws, "auth-alg", "") === "leap" ? "leap" : "dynamic-wep";
        return km;
    }
    readonly property bool usesEap: wifi ? ["dynamic-wep", "wpa-eap", "wpa-eap-suite-b-192"].indexOf(kind) >= 0 : editor.has(dot1x)
    readonly property string eap: (v(dot1x, "eap", ["peap"])[0]) || "peap"

    function setKind(k) {
        const c = {};
        const keep = sec.kind === k;
        if (keep) return;
        switch (k) {
        case "none":
            c[ws] = null; c[dot1x] = null; break;
        case "wep":
            c[ws] = { __replace: true, "key-mgmt": "none", "auth-alg": "open", "wep-key-type": 1, "wep-tx-keyidx": 0 }; c[dot1x] = null; break;
        case "leap":
            c[ws] = { __replace: true, "key-mgmt": "ieee8021x", "auth-alg": "leap" }; c[dot1x] = null; break;
        case "wpa-psk": case "sae":
            c[ws] = { __replace: true, "key-mgmt": k, psk: v(ws, "psk", "") || null }; c[dot1x] = null; break;
        case "owe":
            c[ws] = { __replace: true, "key-mgmt": "owe" }; c[dot1x] = null; break;
        default: // EAP kinds
            c[ws] = { __replace: true, "key-mgmt": k === "dynamic-wep" ? "ieee8021x" : k };
            if (!editor.has(dot1x)) c[dot1x] = { eap: [k === "wpa-eap-suite-b-192" ? "tls" : "peap"], "phase2-auth": "mschapv2" };
        }
        // a WPA/WEP key with the wrong form makes NetworkManager refuse it
        if (c[ws] && c[ws].psk === null) delete c[ws].psk;
        editor.apply(c);
    }

    // where a password is kept: NetworkManager's flags
    readonly property var storeModes: [
        { value: 0, text: i18n("For all users") },
        { value: 1, text: i18n("Only for me") },
        { value: 2, text: i18n("Ask every time") }
    ]

    // ---- Wi-Fi kind ------------------------------------------------------
    ComboCard {
        visible: sec.wifi
        iconName: "security-high"
        title: i18n("Security")
        comboWidth: Kirigami.Units.gridUnit * 14
        model: [
            { value: "none", text: i18n("None (open)") },
            { value: "owe", text: i18n("Enhanced Open (OWE)") },
            { value: "wep", text: i18n("WEP") },
            { value: "leap", text: i18n("LEAP") },
            { value: "dynamic-wep", text: i18n("Dynamic WEP (802.1X)") },
            { value: "wpa-psk", text: i18n("WPA/WPA2 Personal") },
            { value: "sae", text: i18n("WPA3 Personal") },
            { value: "wpa-eap", text: i18n("WPA/WPA2 Enterprise") },
            { value: "wpa-eap-suite-b-192", text: i18n("WPA3 Enterprise 192-bit") }
        ]
        value: sec.kind
        onActivated: val => sec.setKind(val)
    }
    // WPA personal
    NetPasswordCard {
        visible: sec.wifi && (sec.kind === "wpa-psk" || sec.kind === "sae")
        iconName: "lock"
        title: i18n("Password")
        subtitle: value.length > 0 && value.length < 8 ? i18n("At least 8 characters") : ""
        value: sec.v(sec.ws, "psk", "")
        onAccepted: t => { if (t.length >= 8 && t.length <= 64) sec.editor.put(sec.ws, "psk", t); else sec.editor.reject(i18n("A Wi-Fi password has 8 to 64 characters.")); }
    }
    ComboCard {
        visible: sec.wifi && (sec.kind === "wpa-psk" || sec.kind === "sae")
        iconName: "document-save"
        title: i18n("Keep the password")
        model: sec.storeModes
        value: Number(sec.v(sec.ws, "psk-flags", 0))
        onActivated: val => sec.editor.put(sec.ws, "psk-flags", val)
    }
    // WEP
    ColumnLayout {
        visible: sec.wifi && sec.kind === "wep"
        spacing: 4
        Layout.fillWidth: true
        ComboCard {
            iconName: "lock"
            title: i18n("Key type")
            model: [{ value: 1, text: i18n("Key (hex or ASCII)") }, { value: 2, text: i18n("Passphrase") }]
            value: Number(sec.v(sec.ws, "wep-key-type", 1))
            onActivated: val => sec.editor.put(sec.ws, "wep-key-type", val)
        }
        NetPasswordCard {
            iconName: "lock"
            title: i18n("Key")
            value: sec.v(sec.ws, "wep-key0", "")
            onAccepted: t => sec.editor.apply({ "802-11-wireless-security": { "wep-key0": t, "wep-tx-keyidx": 0 } })
        }
        ComboCard {
            iconName: "security-medium"
            title: i18n("Authentication")
            model: [{ value: "open", text: i18n("Open system") }, { value: "shared", text: i18n("Shared key") }]
            value: sec.v(sec.ws, "auth-alg", "open")
            onActivated: val => sec.editor.put(sec.ws, "auth-alg", val)
        }
        ComboCard {
            iconName: "document-save"
            title: i18n("Keep the key")
            model: sec.storeModes
            value: Number(sec.v(sec.ws, "wep-key-flags", 0))
            onActivated: val => sec.editor.put(sec.ws, "wep-key-flags", val)
        }
    }
    // LEAP
    ColumnLayout {
        visible: sec.wifi && sec.kind === "leap"
        spacing: 4
        Layout.fillWidth: true
        TextCard {
            iconName: "user"
            title: i18n("User name")
            text: sec.v(sec.ws, "leap-username", "")
            onAccepted: t => sec.editor.put(sec.ws, "leap-username", t)
        }
        NetPasswordCard {
            iconName: "lock"
            title: i18n("Password")
            value: sec.v(sec.ws, "leap-password", "")
            onAccepted: t => sec.editor.put(sec.ws, "leap-password", t)
        }
    }
    // WPA management frame protection
    ComboCard {
        visible: sec.wifi && sec.kind !== "none" && sec.kind !== "wep" && sec.kind !== "leap"
        iconName: "security-medium"
        title: i18n("Protected management frames")
        model: [
            { value: 0, text: i18n("Default") },
            { value: 1, text: i18n("Off") },
            { value: 2, text: i18n("When possible") },
            { value: 3, text: i18n("Required") }
        ]
        value: Number(sec.v(sec.ws, "pmf", 0))
        onActivated: val => sec.editor.put(sec.ws, "pmf", val)
    }

    // ---- 802.1X ------------------------------------------------------------
    SwitchCard {
        visible: !sec.wifi
        iconName: "security-high"
        title: i18n("Sign in with 802.1X")
        subtitle: i18n("For company networks that ask who you are")
        isOn: sec.editor.has(sec.dot1x)
        onSwitched: on => {
            const c = {};
            c[sec.dot1x] = on ? { eap: ["md5"] } : null;
            sec.editor.apply(c);
        }
    }
    ExpanderCard {
        visible: sec.usesEap
        expanded: true
        iconName: "user-identity"
        title: i18n("Sign-in")
        subtitle: {
            const id = sec.v(sec.dot1x, "identity", "");
            return id !== "" ? id : i18n("Method, identity and certificates");
        }
        ComboCard {
            title: i18n("Method")
            model: {
                const all = [
                    { value: "tls", text: i18n("TLS (certificate)") },
                    { value: "peap", text: i18n("Protected EAP (PEAP)") },
                    { value: "ttls", text: i18n("Tunneled TLS (TTLS)") },
                    { value: "pwd", text: i18n("Password (PWD)") },
                    { value: "fast", text: i18n("FAST") },
                    { value: "leap", text: i18n("LEAP") },
                    { value: "md5", text: i18n("MD5") }
                ];
                // MD5 is only for wired networks; Suite B only TLS
                if (sec.kind === "wpa-eap-suite-b-192") return all.filter(m => m.value === "tls");
                return sec.wifi ? all.filter(m => m.value !== "md5") : all;
            }
            value: sec.eap
            onActivated: val => {
                const c = { eap: [val] };
                if (val === "peap" || val === "fast") c["phase2-auth"] = "mschapv2";
                else if (val === "ttls") c["phase2-auth"] = "pap";
                else c["phase2-auth"] = null;
                sec.editor.apply({ "802-1x": c });
            }
        }
        TextCard {
            title: i18n("Identity")
            text: sec.v(sec.dot1x, "identity", "")
            onAccepted: t => sec.editor.put(sec.dot1x, "identity", t)
        }
        TextCard {
            visible: ["peap", "ttls", "fast"].indexOf(sec.eap) >= 0
            title: i18n("Anonymous identity")
            placeholder: i18n("Optional")
            text: sec.v(sec.dot1x, "anonymous-identity", "")
            onAccepted: t => sec.editor.put(sec.dot1x, "anonymous-identity", t === "" ? null : t)
        }
        NetPasswordCard {
            visible: sec.eap !== "tls"
            title: i18n("Password")
            value: sec.v(sec.dot1x, "password", "")
            onAccepted: t => sec.editor.put(sec.dot1x, "password", t)
        }
        ComboCard {
            visible: sec.eap !== "tls"
            title: i18n("Keep the password")
            model: sec.storeModes
            value: Number(sec.v(sec.dot1x, "password-flags", 0))
            onActivated: val => sec.editor.put(sec.dot1x, "password-flags", val)
        }
        ComboCard {
            visible: ["peap", "ttls", "fast"].indexOf(sec.eap) >= 0
            title: i18n("Inner authentication")
            model: (sec.eap === "ttls" ? ["pap", "mschap", "mschapv2", "chap", "md5", "gtc"]
                    : sec.eap === "fast" ? ["gtc", "mschapv2"]
                    : ["mschapv2", "md5", "gtc"]).map(m => ({ value: m, text: m.toUpperCase() }))
            value: sec.v(sec.dot1x, "phase2-auth", "")
            onActivated: val => sec.editor.put(sec.dot1x, "phase2-auth", val)
        }
        ComboCard {
            visible: sec.eap === "peap"
            title: i18n("PEAP version")
            model: [{ value: "", text: i18n("Automatic") }, { value: "0", text: "0" }, { value: "1", text: "1" }]
            value: sec.v(sec.dot1x, "phase1-peapver", "")
            onActivated: val => sec.editor.put(sec.dot1x, "phase1-peapver", val === "" ? null : val)
        }
        ComboCard {
            visible: sec.eap === "fast"
            title: i18n("PAC provisioning")
            model: [
                { value: "0", text: i18n("Off") },
                { value: "1", text: i18n("Anonymous") },
                { value: "2", text: i18n("Authenticated") },
                { value: "3", text: i18n("Both") }
            ]
            value: sec.v(sec.dot1x, "phase1-fast-provisioning", "0")
            onActivated: val => sec.editor.put(sec.dot1x, "phase1-fast-provisioning", val)
        }
        PathCard {
            visible: sec.eap === "fast"
            title: i18n("PAC file")
            folder: false
            path: sec.v(sec.dot1x, "pac-file", "")
            onPicked: p => sec.editor.put(sec.dot1x, "pac-file", p)
        }
        SwitchCard {
            visible: ["tls", "peap", "ttls"].indexOf(sec.eap) >= 0
            title: i18n("Trust the system's certificates")
            isOn: sec.v(sec.dot1x, "system-ca-certs", false) === true
            onSwitched: on => sec.editor.put(sec.dot1x, "system-ca-certs", on)
        }
        PathCard {
            visible: ["tls", "peap", "ttls"].indexOf(sec.eap) >= 0
            title: i18n("CA certificate")
            folder: false
            nameFilters: [i18n("Certificates (*.pem *.crt *.cer *.der *.p12)"), i18n("All files (*)")]
            path: sec.v(sec.dot1x, "ca-cert", "")
            onPicked: p => sec.editor.put(sec.dot1x, "ca-cert", p)
        }
        TextCard {
            visible: ["tls", "peap", "ttls"].indexOf(sec.eap) >= 0
            title: i18n("Server domain")
            subtitle: i18n("The certificate of the server must end in this")
            placeholder: i18n("Optional")
            text: sec.v(sec.dot1x, "domain-suffix-match", "")
            onAccepted: t => sec.editor.put(sec.dot1x, "domain-suffix-match", t === "" ? null : t)
        }
        PathCard {
            visible: sec.eap === "tls"
            title: i18n("Your certificate")
            folder: false
            nameFilters: [i18n("Certificates (*.pem *.crt *.cer *.der *.p12)"), i18n("All files (*)")]
            path: sec.v(sec.dot1x, "client-cert", "")
            onPicked: p => sec.editor.put(sec.dot1x, "client-cert", p)
        }
        PathCard {
            visible: sec.eap === "tls"
            title: i18n("Private key")
            folder: false
            nameFilters: [i18n("Keys (*.pem *.key *.der *.p12)"), i18n("All files (*)")]
            path: sec.v(sec.dot1x, "private-key", "")
            onPicked: p => sec.editor.put(sec.dot1x, "private-key", p)
        }
        NetPasswordCard {
            visible: sec.eap === "tls"
            title: i18n("Key password")
            value: sec.v(sec.dot1x, "private-key-password", "")
            onAccepted: t => sec.editor.put(sec.dot1x, "private-key-password", t)
        }
    }
}
