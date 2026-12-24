/*
    Shows the password prompt with made-up requests (TestAgent: no system
    bus, no polkitd, no helper; the right password is "test-password") and
    checks it: message and icon, the details, a wrong and the right
    password, Cancel, polkitd withdrawing a request, and the list of users
    when several may authenticate. With REBREEZE_POLKIT_SHOTS=folder it
    saves a picture of every state. Run it with tests/run.sh (a throw-away
    session).

    SPDX-License-Identifier: GPL-2.0-or-later
*/
import QtQuick
import ReBreeze.PolkitAgent

Item {
    id: test
    property int failed: 0
    property int passed: 0
    property int step: 0
    property var req: null
    property var win: null

    function check(name, ok, detail) {
        if (ok) { passed++; console.warn("PASS", name); }
        else { failed++; console.warn("FAIL", name, detail === undefined ? "" : JSON.stringify(detail)); }
    }
    function shot(name) {
        if (testOutput === "" || !TestAgent.window) return;
        console.warn("SHOT", name, TestAgent.grab(TestAgent.window, testOutput + "/" + name + ".png"));
    }
    function find(name, item) {
        if (item === undefined) item = TestAgent.window ? TestAgent.window.contentItem : null;
        if (!item) return null;
        if (item.objectName === name) return item;
        for (let i = 0; i < item.children.length; ++i) {
            const f = find(name, item.children[i]);
            if (f) return f;
        }
        return null;
    }

    readonly property var testUser: ({ userName: "testuser", displayName: "Test User", icon: "user-identity" })

    Timer {
        interval: 700
        repeat: true
        running: true
        onTriggered: {
            const field = test.find("password");
            switch (test.step++) {
            case 0:
                test.req = TestAgent.begin({
                    actionId: "org.example.test.install",
                    message: "Authentication is required to install software",
                    iconName: "system-software-install",
                    description: "Install software",
                    vendor: "ReBreeze Test",
                    program: "/usr/bin/example-tool",
                    details: { command_line: "/usr/bin/example-tool --install demo-package", "polkit.caller-pid": "4242" },
                    identities: [test.testUser]
                });
                break;
            case 1: {
                test.win = TestAgent.window;
                check("dialog opens", test.win !== null && test.win.visible);
                const msg = test.find("message");
                check("message shown", msg !== null && msg.text === "Authentication is required to install software", msg ? msg.text : null);
                const icon = test.find("actionIcon");
                check("icon shown", icon !== null && icon.source === "system-software-install" && icon.valid, icon ? [icon.source, icon.valid] : null);
                check("one user, no list", test.find("identities") !== null && !test.find("identities").visible
                      && test.find("identityName").text === "Test User");
                check("password asked", test.req.prompt !== "" && !test.req.busy, [test.req.prompt, test.req.busy]);
                check("password field has focus", field !== null && field.activeFocus);
                check("details folded", !test.find("details").visible);
                check("authenticate off while empty", !test.find("authenticate").enabled);
                test.shot("dialog");
                test.find("detailsButton").toggle();
                break;
            }
            case 2: {
                const d = test.find("details");
                check("details open", d.visible && d.height > 0);
                const id = test.find("actionId");
                check("details show the action id", id !== null && id.visible && id.value === "org.example.test.install");
                const rows = test.req.details;
                check("details without polkit's own entries", rows.length === 1 && rows[0].value.indexOf("demo-package") > 0, rows);
                test.shot("details");
                test.find("detailsButton").toggle();
                field.text = "wrong-password";
                check("authenticate on with a password", test.find("authenticate").enabled);
                field.accepted();
                break;
            }
            case 3:
                // FakeSession takes a second: still checking
                check("busy after a wrong password", test.req.busy && test.find("busy").visible);
                break;
            case 4: {
                check("wrong password: error shown", test.req.error !== "" && test.find("error").visible, test.req.error);
                check("wrong password: field cleared", field.text === "", field.text);
                check("wrong password: still open", test.req.result === "" && TestAgent.window === test.win);
                check("asked again", test.req.prompt !== "" && !test.req.busy);
                test.shot("wrong-password");
                field.text = TestAgent.password;
                field.accepted();
                break;
            }
            case 5:
                check("busy while checking", test.req.busy && test.find("busy").visible);
                test.shot("busy");
                break;
            case 6:
                check("right password: success", test.req.result === "success", test.req.result);
                check("right password: dialog closed", TestAgent.window === null);
                test.req = TestAgent.begin({
                    actionId: "org.freedesktop.systemd1.manage-units",
                    message: "Authentication is required to restart the service “example.service”.",
                    iconName: "",
                    vendor: "The systemd Project",
                    program: "/usr/bin/systemctl",
                    identities: [test.testUser, { userName: "testadmin", displayName: "Test Admin", icon: "system-users" }]
                });
                break;
            case 7: {
                const box = test.find("identities");
                check("two users: a list", box !== null && box.visible && box.count === 2, box ? box.count : null);
                check("two users: names", box && box.textAt(0).startsWith("Test User") && box.textAt(1) === "Test Admin (testadmin)");
                check("two users: icons", box && box.iconAt(1) === "system-users");
                check("no icon: password icon", test.find("actionIcon").source === "dialog-password");
                test.shot("identities");
                box.currentIndex = 1;
                box.activated(1);
                break;
            }
            case 8:
                check("other user chosen", test.req.identity === 1 && test.find("identities").currentText === "Test Admin (testadmin)");
                check("asked again for the other user", test.req.prompt !== "" && !test.req.busy);
                test.shot("identities-admin");
                test.find("cancel").clicked();
                break;
            case 9:
                check("cancel reports cancel", test.req.result === "cancelled", test.req.result);
                check("cancel closes", TestAgent.window === null);
                test.req = TestAgent.begin({
                    actionId: "org.example.test.withdraw",
                    message: "Authentication is required to change the system time",
                    iconName: "preferences-system-time",
                    identities: [test.testUser]
                });
                break;
            case 10:
                check("third dialog opens", TestAgent.window !== null);
                test.find("password").text = "x";
                TestAgent.withdraw(test.req);
                break;
            case 11:
                check("withdrawn by polkitd: cancelled", test.req.result === "cancelled", test.req.result);
                check("withdrawn by polkitd: closed", TestAgent.window === null);
                // polkitd missing at the start (the system bus leads nowhere): keeps trying
                TestAgent.startRetry(100);
                break;
            case 12:
                check("no polkitd: registration is tried again", TestAgent.attempts() >= 3, TestAgent.attempts());
                console.warn("RESULT", test.passed, "passed,", test.failed, "failed");
                Qt.exit(test.failed > 0 ? 1 : 0);
                break;
            }
        }
    }
}
