// The 0-Space installer: a window in the Dome that puts the ship on this
// machine. The stick boots straight into it.
//
//   Welcome -> Connection -> Disk -> Aristh -> Confirm -> Installing -> Ready
//
// It only asks; the installing is installer/0space-install-core's, which it
// runs and watches. Colours.qml (from lib/palette.nix) is generated beside
// this file when the stick is built; ZEROSPACE_DOME names the Dome to stand in.
//
// Keyboard: Tab and Shift+Tab move between fields, Enter goes on, Escape goes
// back. Ctrl+Alt+F2 has the text installer, if this window ever can't help.

import QtQuick
import Quickshell
import Quickshell.Wayland
import Quickshell.Io

ShellRoot {
    id: root

    // ------------------------------------------------------------ look
    readonly property color night: Colours.night
    readonly property color hull: Colours.hull
    readonly property color line: Colours.line
    readonly property color fur: Colours.fur
    readonly property color tan: Colours.tan
    readonly property color glass: Colours.glass
    readonly property color ink: Colours.text
    readonly property color red: Colours.red
    readonly property string sans: "Noto Sans"
    readonly property string mono: "Maple Mono NF"
    readonly property string script: "0-Space Script"
    function a(c, alpha) { return Qt.rgba(c.r, c.g, c.b, alpha) }

    // ------------------------------------------------------------ state
    readonly property var pages: ["Welcome", "Connection", "Disk", "Aristh", "Confirm", "Installing", "Ready"]
    property int page: 0
    property bool online: false
    property var networks: []          // [{ ssid, signal, secure }]
    property string chosenNetwork: ""
    property string netError: ""
    property bool connecting: false
    property var disks: []             // [{ path, size, model, removable }]
    property int chosenDisk: -1
    property string shipName: "dome"
    property string userName: ""
    property string password: ""
    property string password2: ""
    property string formError: ""
    property bool armed: false         // Erase needs a second press
    property int stepNo: 0
    property int stepOf: 6
    property string stepText: ""
    property var logLines: []
    property string failure: ""
    property bool done: false

    readonly property var disk: chosenDisk >= 0 && chosenDisk < disks.length ? disks[chosenDisk] : null

    function go(p) {
        formError = ""; armed = false;
        page = p;
        if (p !== 3) keys.forceActiveFocus();
        if (p === 1) checkOnline.running = true;
        if (p === 2) listDisks.running = true;
    }
    function next() {
        switch (page) {
        case 0: go(1); break;
        case 1: if (online) go(2); break;
        case 2: if (disk) go(3); break;
        case 3:
            if (!userName.trim()) { formError = "A name is needed."; return; }
            if (!password) { formError = "A password is needed."; return; }
            if (password !== password2) { formError = "The passwords don't match."; return; }
            go(4); break;
        case 4:
            if (!armed) { armed = true; disarm.restart(); return; }
            install(); break;
        case 6: if (done) Quickshell.execDetached(["systemctl", "reboot"]); break;
        }
    }
    function back() { if (page > 0 && page < 5) go(page - 1); }

    // ------------------------------------------------------------ the connection
    // Online means the NixOS cache answers: a few parts are fetched from it.
    // ZEROSPACE_INSTALLER_TEST=1 (the VM test, which has no network) skips
    // the connection check. Nothing else changes.
    readonly property bool testing: Quickshell.env("ZEROSPACE_INSTALLER_TEST") === "1"
    Process {
        id: checkOnline
        command: ["curl", "-sfI", "--max-time", "6", "https://cache.nixos.org/nix-cache-info"]
        onExited: (code) => {
            root.online = code === 0 || root.testing;
            if (!root.online) scan.running = true;
        }
    }
    Timer {   // a cable plugged in, or a network joined elsewhere, is noticed
        interval: 5000; repeat: true
        running: root.page === 1 && !root.online && !root.connecting
        onTriggered: checkOnline.running = true
    }
    Process {
        id: scan
        command: ["nmcli", "-t", "-f", "SSID,SIGNAL,SECURITY", "device", "wifi", "list", "--rescan", "yes"]
        stdout: StdioCollector {
            onStreamFinished: {
                const seen = {};
                const found = [];
                for (const l of text.split("\n")) {
                    // nmcli escapes ':' inside fields as '\:'
                    const f = l.replace(/\\:/g, "\u0001").split(":").map(s => s.replace(/\u0001/g, ":"));
                    if (f.length < 3 || !f[0] || seen[f[0]]) continue;
                    seen[f[0]] = true;
                    found.push({ ssid: f[0], signal: parseInt(f[1]) || 0, secure: f[2] !== "" && f[2] !== "--" });
                }
                found.sort((x, y) => y.signal - x.signal);
                root.networks = found;
            }
        }
    }
    Process {
        id: join
        property string ssid: ""
        property string pass: ""
        command: pass ? ["nmcli", "device", "wifi", "connect", ssid, "password", pass]
                      : ["nmcli", "device", "wifi", "connect", ssid]
        stderr: StdioCollector { id: joinErr }
        onExited: (code) => {
            root.connecting = false;
            if (code === 0) { root.netError = ""; checkOnline.running = true; }
            else root.netError = (joinErr.text.split("\n").find(s => s.trim()) || "Couldn't join " + ssid + ".")
                                   .replace(/^Error: /, "");
        }
    }
    function connect(ssid, pass) {
        netError = ""; connecting = true;
        join.ssid = ssid; join.pass = pass || "";
        join.running = true;
    }

    // ------------------------------------------------------------ disks
    Process {
        id: listDisks
        command: ["lsblk", "-dJpbo", "NAME,SIZE,MODEL,RM,TRAN", "-e", "2,7,11"]
        stdout: StdioCollector {
            onStreamFinished: {
                let d = [];
                try { d = JSON.parse(text).blockdevices || []; } catch (e) {}
                // Not RAM disks (zram), and nothing too small to hold the ship.
                d = d.filter(x => !/\/zram\d+$/.test(x.name) && Number(x.size) >= 16e9);
                root.disks = d.map(x => ({
                    path: x.name,
                    size: root.human(x.size),
                    model: (x.model || "").trim() || "Disk",
                    removable: x.rm === true || x.rm === "1" || x.tran === "usb"
                }));
                // Choose the first internal disk, never the stick itself.
                const i = root.disks.findIndex(x => !x.removable);
                root.chosenDisk = root.chosenDisk >= 0 && root.chosenDisk < root.disks.length
                    ? root.chosenDisk : i;
            }
        }
    }
    function human(bytes) {
        const n = Number(bytes);
        if (n >= 1e12) return (n / 1e12).toFixed(n >= 1e13 ? 0 : 1) + " TB";
        return Math.round(n / 1e9) + " GB";
    }

    // ------------------------------------------------------------ installing
    Process {
        id: core
        // As root, through sudo (the window itself isn't root: Wayfire won't
        // run as root). The answers go in the environment, the password on
        // standard input.
        command: ["sudo", "-n", "--preserve-env=ZS_DISK,ZS_HOST,ZS_USER",
                  Quickshell.env("ZEROSPACE_INSTALL_CORE") || "0space-install-core"]
        stdinEnabled: true
        onStarted: { write(root.password + "\n"); }
        stdout: SplitParser {
            onRead: (l) => {
                if (l.startsWith("STEP ")) {
                    const p = l.split(" ");
                    root.stepNo = parseInt(p[1]); root.stepOf = parseInt(p[2]);
                    root.stepText = p.slice(3).join(" ");
                } else if (l.startsWith("LOG ")) {
                    root.addLog(l.slice(4));
                } else if (l.startsWith("FAIL ")) {
                    root.failure = l.slice(5);
                } else if (l === "DONE") {
                    root.done = true;
                }
            }
        }
        stderr: SplitParser { onRead: (l) => root.addLog(l) }
        onExited: (code) => {
            if (root.done) { root.page = 6; return; }
            if (!root.failure) root.failure = "The installer stopped (code " + code + ") before it finished.";
        }
    }
    function addLog(l) {
        const lines = logLines.concat([l]);
        logLines = lines.length > 200 ? lines.slice(lines.length - 200) : lines;
    }
    function install() {
        failure = ""; done = false; stepNo = 0; stepText = "Starting"; logLines = [];
        core.environment = { ZS_DISK: disk.path, ZS_HOST: shipName.trim() || "dome", ZS_USER: userName.trim() };
        page = 5;
        core.running = true;
    }
    Timer { id: disarm; interval: 4000; onTriggered: root.armed = false }

    // ------------------------------------------------------------ pieces
    // One label in both scripts: the Andalite above, the English below.
    component Heading: Column {
        property string text
        property real size: 30
        spacing: 2
        Text {
            text: parent.text.toLowerCase()
            color: root.a(root.fur, 0.75)
            font.family: root.script
            font.pixelSize: Math.round(parent.size * 0.62)
        }
        Text {
            text: parent.text
            color: root.tan
            font.family: root.sans
            font.pixelSize: parent.size
            font.weight: Font.DemiBold
        }
    }

    component Thought: Text {
        color: root.glass
        font.family: root.mono
        font.pixelSize: 15
        wrapMode: Text.WordWrap
    }

    component Plain: Text {
        color: root.ink
        font.family: root.sans
        font.pixelSize: 17
        wrapMode: Text.WordWrap
        lineHeight: 1.15
    }

    component Button: Rectangle {
        id: b
        property string text
        property bool primary: false
        property bool danger: false
        property bool enabled2: true
        signal clicked
        activeFocusOnTab: true
        implicitWidth: Math.max(150, label.implicitWidth + 44)
        implicitHeight: 46
        radius: height / 2
        opacity: enabled2 ? 1 : 0.4
        readonly property color tone: danger ? root.red : primary ? root.fur : root.line
        color: mouse.containsMouse || activeFocus ? root.a(tone, primary || danger ? 0.95 : 0.6)
                                                  : root.a(tone, primary || danger ? 0.75 : 0.35)
        border.color: activeFocus ? root.glass : root.a(tone, 0.9)
        border.width: activeFocus ? 2 : 1
        Behavior on color { ColorAnimation { duration: 120 } }
        Text {
            id: label
            anchors.centerIn: parent
            text: b.text
            color: b.primary || b.danger ? root.night : root.ink
            font.family: root.sans
            font.pixelSize: 16
            font.weight: Font.DemiBold
        }
        MouseArea {
            id: mouse
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: if (b.enabled2) b.clicked()
        }
        Keys.onReturnPressed: if (enabled2) clicked()
        Keys.onSpacePressed: if (enabled2) clicked()
    }

    component Field: Rectangle {
        id: f
        property alias text: input.text
        property string label
        property bool secret: false
        property alias input: input
        signal accepted
        implicitWidth: 420
        implicitHeight: 54
        radius: 12
        color: root.a(root.night, 0.55)
        border.color: input.activeFocus ? root.glass : root.a(root.fur, 0.45)
        border.width: input.activeFocus ? 2 : 1
        Text {
            x: 16; y: 7
            text: f.label
            color: root.a(root.tan, 0.9)
            font.family: root.sans
            font.pixelSize: 12
        }
        TextInput {
            id: input
            x: 16; y: 24
            width: parent.width - 32
            color: root.ink
            selectionColor: root.fur
            font.family: root.sans
            font.pixelSize: 17
            echoMode: f.secret ? TextInput.Password : TextInput.Normal
            passwordCharacter: "◆"
            clip: true
            activeFocusOnTab: true
            onAccepted: f.accepted()
        }
        MouseArea { anchors.fill: parent; cursorShape: Qt.IBeamCursor; onClicked: input.forceActiveFocus() }
    }

    // A row in a list: Wi-Fi networks and disks.
    component Choice: Rectangle {
        id: c
        property string title
        property string detail
        property bool chosen: false
        property bool muted: false
        property bool goesOn: false       // Enter picks it and goes on
        signal picked
        width: parent ? parent.width : 400
        height: 58
        radius: 12
        activeFocusOnTab: true
        color: chosen ? root.a(root.fur, 0.30) : (hover.containsMouse || activeFocus ? root.a(root.fur, 0.14) : root.a(root.night, 0.35))
        border.color: chosen ? root.fur : activeFocus ? root.glass : root.a(root.line, 0.9)
        border.width: chosen || activeFocus ? 2 : 1
        opacity: muted ? 0.55 : 1
        Text {
            x: 18; anchors.verticalCenter: parent.verticalCenter; anchors.verticalCenterOffset: c.detail ? -9 : 0
            width: parent.width - 36; elide: Text.ElideRight
            text: c.title; color: root.ink
            font.family: root.sans; font.pixelSize: 17; font.weight: Font.Medium
        }
        Text {
            x: 18; anchors.verticalCenter: parent.verticalCenter; anchors.verticalCenterOffset: 12
            width: parent.width - 36; elide: Text.ElideRight
            visible: c.detail !== ""
            text: c.detail; color: root.a(root.ink, 0.65)
            font.family: root.sans; font.pixelSize: 13
        }
        MouseArea { id: hover; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: c.picked() }
        Keys.onReturnPressed: { picked(); if (goesOn) root.next(); }
        Keys.onEscapePressed: root.back()
        Keys.onSpacePressed: picked()
    }

    // ------------------------------------------------------------ the window
    PanelWindow {
        id: win
        anchors { top: true; bottom: true; left: true; right: true }
        exclusionMode: ExclusionMode.Ignore
        color: root.night
        WlrLayershell.layer: WlrLayer.Top
        WlrLayershell.namespace: "0space-installer"
        WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive

        // The Dome, darkened so the glass reads over it.
        Image {
            anchors.fill: parent
            source: "file://" + (Quickshell.env("ZEROSPACE_DOME") || "/etc/0space-installer/dome.png")
            fillMode: Image.PreserveAspectCrop
            asynchronous: true
        }
        Rectangle {
            anchors.fill: parent
            gradient: Gradient {
                GradientStop { position: 0.0; color: root.a(root.night, 0.55) }
                GradientStop { position: 1.0; color: root.a(root.night, 0.80) }
            }
        }

        // Title, top left.
        Column {
            x: 48; y: 40
            spacing: 2
            Text { text: "0-space linux"; color: root.a(root.fur, 0.8); font.family: root.script; font.pixelSize: 18 }
            Text { text: "0-Space Linux"; color: root.tan; font.family: root.sans; font.pixelSize: 22; font.weight: Font.DemiBold }
        }

        // Where you are, top right: a pill per stage.
        Row {
            anchors { top: parent.top; right: parent.right; topMargin: 48; rightMargin: 48 }
            spacing: 8
            Repeater {
                model: root.pages
                Rectangle {
                    required property int index
                    required property string modelData
                    height: 26; radius: 13
                    width: index === root.page ? tag.implicitWidth + 26 : 26
                    color: index === root.page ? root.a(root.fur, 0.85)
                         : index < root.page ? root.a(root.fur, 0.40) : root.a(root.line, 0.5)
                    Behavior on width { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }
                    Text {
                        id: tag
                        anchors.centerIn: parent
                        visible: index === root.page
                        text: modelData
                        color: root.night
                        font.family: root.sans; font.pixelSize: 13; font.weight: Font.DemiBold
                    }
                }
            }
        }

        // The glass panel everything happens in.
        Rectangle {
            id: panel
            width: Math.min(parent.width - 96, 780)
            height: Math.min(parent.height - 200, 600)
            anchors.centerIn: parent
            anchors.verticalCenterOffset: 20
            radius: 24
            color: root.a(root.hull, 0.78)
            border.color: root.a(root.fur, 0.55)
            border.width: 1
            // a soft glow along the top edge, like light on glass
            Rectangle {
                anchors { left: parent.left; right: parent.right; top: parent.top; margins: 1 }
                height: 90; radius: 23
                gradient: Gradient {
                    GradientStop { position: 0.0; color: root.a(root.glass, 0.10) }
                    GradientStop { position: 1.0; color: "transparent" }
                }
            }

            Item {
                id: body
                anchors { fill: parent; margins: 40; bottomMargin: 104 }

                // --- 0: welcome ---
                Column {
                    visible: root.page === 0
                    anchors.fill: parent
                    spacing: 22
                    Heading { text: "An Andalite Dome ship"; size: 34 }
                    Plain {
                        width: parent.width
                        text: "This puts 0-Space Linux on this machine: the Dome, the carousel, Mirrorwave and the rest. It takes about ten minutes, and asks only for a connection, a disk and your name."
                    }
                    Column {
                        width: parent.width
                        spacing: 10
                        Repeater {
                            model: [
                                ["Connection", "a cable or Wi-Fi, for a few parts made for this machine"],
                                ["Disk", "where the ship goes"],
                                ["Aristh", "your name and password, and the ship's name"]
                            ]
                            Row {
                                required property var modelData
                                required property int index
                                spacing: 14
                                Rectangle {
                                    width: 30; height: 30; radius: 15
                                    color: root.a(root.fur, 0.25)
                                    border.color: root.a(root.fur, 0.8)
                                    Text { anchors.centerIn: parent; text: index + 1; color: root.glass; font.family: root.sans; font.pixelSize: 15; font.weight: Font.DemiBold }
                                }
                                Text {
                                    anchors.verticalCenter: parent.verticalCenter
                                    textFormat: Text.StyledText
                                    text: "<b>" + modelData[0] + "</b>  \u00B7  " + modelData[1]
                                    color: root.ink; font.family: root.sans; font.pixelSize: 16
                                }
                            }
                        }
                    }
                    Plain {
                        width: parent.width
                        color: root.a(root.tan, 0.95)
                        text: "Everything on the disk you choose will be erased."
                    }
                    Thought { width: parent.width; text: "< Dome integrity nominal. Awaiting the aristh. >" }
                }

                // --- 1: connection ---
                Column {
                    visible: root.page === 1
                    anchors.fill: parent
                    spacing: 16
                    Heading { text: root.online ? "Connected" : "A connection" }
                    Plain {
                        width: parent.width
                        text: root.online
                            ? "The ship can reach home. A few parts made for this machine's own hardware will be fetched during the installation."
                            : "A few parts made for this machine's own hardware are fetched while installing, so the ship needs a connection. Plug in a cable or choose a network."
                    }
                    ListView {
                        id: netList
                        visible: !root.online
                        width: parent.width
                        height: parent.height - 220
                        clip: true
                        spacing: 8
                        model: root.networks
                        delegate: Choice {
                            required property var modelData
                            required property int index
                            width: netList.width
                            title: modelData.ssid
                            detail: (modelData.secure ? "Secured" : "Open") + " · signal " + modelData.signal + "%"
                            chosen: root.chosenNetwork === modelData.ssid
                            onPicked: {
                                root.chosenNetwork = modelData.ssid;
                                if (!modelData.secure) root.connect(modelData.ssid, "");
                                else netPass.input.forceActiveFocus();
                            }
                        }
                        Text {
                            anchors.centerIn: parent
                            visible: root.networks.length === 0
                            text: scan.running ? "Looking for networks…" : "No networks found."
                            color: root.a(root.ink, 0.6); font.family: root.sans; font.pixelSize: 15
                        }
                    }
                    Row {
                        visible: !root.online && root.chosenNetwork !== ""
                        spacing: 12
                        Field {
                            id: netPass
                            label: "Password for " + root.chosenNetwork
                            secret: true
                            implicitWidth: 380
                            onAccepted: root.connect(root.chosenNetwork, text)
                        }
                        Button {
                            anchors.verticalCenter: parent.verticalCenter
                            text: root.connecting ? "Joining…" : "Join"
                            primary: true
                            enabled2: !root.connecting
                            onClicked: root.connect(root.chosenNetwork, netPass.text)
                        }
                    }
                    Plain { visible: root.netError !== ""; width: parent.width; color: root.red; text: root.netError; font.pixelSize: 15 }
                }

                // --- 2: disk ---
                Column {
                    visible: root.page === 2
                    anchors.fill: parent
                    spacing: 16
                    Heading { text: "The disk" }
                    Plain { width: parent.width; text: "Choose where the ship goes. Everything on it will be erased." }
                    ListView {
                        id: diskList
                        width: parent.width
                        height: parent.height - 130
                        clip: true
                        spacing: 8
                        model: root.disks
                        delegate: Choice {
                            required property var modelData
                            required property int index
                            width: diskList.width
                            title: modelData.model + "  ·  " + modelData.size
                            detail: modelData.path + (modelData.removable ? "  ·  removable (perhaps this stick)" : "")
                            chosen: root.chosenDisk === index
                            muted: modelData.removable
                            goesOn: true
                            onPicked: root.chosenDisk = index
                        }
                        Text {
                            anchors.centerIn: parent
                            visible: root.disks.length === 0
                            text: listDisks.running ? "Looking for disks…" : "No disks found."
                            color: root.a(root.ink, 0.6); font.family: root.sans; font.pixelSize: 15
                        }
                    }
                }

                // --- 3: aristh ---
                Column {
                    visible: root.page === 3
                    anchors.fill: parent
                    spacing: 14
                    onVisibleChanged: if (visible) nameField.input.forceActiveFocus()
                    Heading { text: "The aristh" }
                    Row {
                        spacing: 14
                        Field {
                            id: nameField
                            label: "Your name (for logging in)"
                            implicitWidth: (body.width - 14) / 2
                            text: root.userName
                            onTextChanged: root.userName = text
                            onAccepted: shipField.input.forceActiveFocus()
                        }
                        Field {
                            id: shipField
                            label: "The ship's name"
                            implicitWidth: (body.width - 14) / 2
                            text: root.shipName
                            onTextChanged: root.shipName = text
                            onAccepted: pass1.input.forceActiveFocus()
                        }
                    }
                    Row {
                        spacing: 14
                        Field {
                            id: pass1
                            label: "Password"
                            secret: true
                            implicitWidth: (body.width - 14) / 2
                            text: root.password
                            onTextChanged: root.password = text
                            onAccepted: pass2.input.forceActiveFocus()
                        }
                        Field {
                            id: pass2
                            label: "Password again"
                            secret: true
                            implicitWidth: (body.width - 14) / 2
                            text: root.password2
                            onTextChanged: root.password2 = text
                            onAccepted: root.next()
                        }
                    }
                    Plain { visible: root.formError !== ""; color: root.red; text: root.formError; font.pixelSize: 15 }
                    Thought {
                        width: parent.width
                        text: "< Names are made lowercase for logging in. The ship's name is how it's known on a network. >"
                    }
                }

                // --- 4: confirm ---
                Column {
                    visible: root.page === 4
                    anchors.fill: parent
                    spacing: 18
                    Heading { text: "Ready to install" }
                    Grid {
                        columns: 2
                        columnSpacing: 24
                        rowSpacing: 10
                        Repeater {
                            model: root.disk ? [
                                "Disk", root.disk.model + " · " + root.disk.size + " (" + root.disk.path + ")",
                                "Ship", root.shipName.trim() || "dome",
                                "Aristh", root.userName.trim().toLowerCase(),
                                "Connection", root.online ? "Ready" : "None"
                            ] : []
                            Text {
                                required property int index
                                required property string modelData
                                text: modelData
                                color: index % 2 === 0 ? root.a(root.tan, 0.9) : root.ink
                                font.family: root.sans; font.pixelSize: 17
                            }
                        }
                    }
                    Rectangle {
                        width: parent.width; height: warn.implicitHeight + 28; radius: 14
                        color: root.a(root.red, root.armed ? 0.30 : 0.16)
                        border.color: root.a(root.red, 0.8)
                        Plain {
                            id: warn
                            anchors { left: parent.left; right: parent.right; verticalCenter: parent.verticalCenter; margins: 16 }
                            text: root.armed
                                ? "Press Erase and install once more to begin. Everything on " + (root.disk ? root.disk.model : "the disk") + " will be lost."
                                : "Everything on " + (root.disk ? root.disk.model + " (" + root.disk.size + ")" : "the disk") + " will be erased. This can't be undone."
                        }
                    }
                }

                // --- 5: installing ---
                Column {
                    visible: root.page === 5
                    anchors.fill: parent
                    spacing: 16
                    Heading { text: root.failure ? "The installation stopped" : "Assembling the Dome" }
                    Plain {
                        width: parent.width
                        text: root.failure ? root.failure
                              : (root.stepText + (root.stepNo ? "  (" + root.stepNo + " of " + root.stepOf + ")" : ""))
                        color: root.failure ? root.red : root.ink
                    }
                    // Progress: a bar per stage, the current one breathing.
                    Row {
                        width: parent.width
                        spacing: 6
                        Repeater {
                            model: root.stepOf
                            Rectangle {
                                id: bar
                                required property int index
                                width: (parent.width - 6 * (root.stepOf - 1)) / root.stepOf
                                height: 8; radius: 4
                                color: index + 1 < root.stepNo ? root.fur
                                     : index + 1 === root.stepNo ? (root.failure ? root.red : root.glass)
                                     : root.a(root.line, 0.7)
                                SequentialAnimation on opacity {
                                    running: index + 1 === root.stepNo && !root.failure && !root.done
                                    loops: Animation.Infinite
                                    NumberAnimation { to: 0.45; duration: 700 }
                                    NumberAnimation { to: 1; duration: 700 }
                                    onRunningChanged: if (!running) bar.opacity = 1
                                }
                            }
                        }
                    }
                    // The core's own words, newest at the bottom.
                    Rectangle {
                        width: parent.width
                        height: parent.height - 150
                        radius: 12
                        color: root.a(root.night, 0.6)
                        border.color: root.a(root.line, 0.9)
                        ListView {
                            id: logView
                            anchors { fill: parent; margins: 12 }
                            clip: true
                            model: root.logLines
                            onCountChanged: positionViewAtEnd()
                            delegate: Text {
                                required property string modelData
                                width: logView.width
                                text: modelData
                                elide: Text.ElideRight
                                color: root.a(root.ink, 0.75)
                                font.family: root.mono; font.pixelSize: 12
                            }
                        }
                    }
                }

                // --- 6: ready ---
                Column {
                    visible: root.page === 6
                    anchors.fill: parent
                    spacing: 22
                    Heading { text: "The ship is ready"; size: 34 }
                    Plain {
                        width: parent.width
                        text: "The Dome ship " + (root.shipName.trim() || "dome") + " is installed. Restart, and remove the stick when the screen goes dark. Log in as " + root.userName.trim().toLowerCase() + "."
                    }
                    Thought { width: parent.width; text: "< Welcome aboard, aristh. >" }
                }
            }

            // Back and on, bottom of the panel.
            Row {
                anchors { left: parent.left; bottom: parent.bottom; margins: 32 }
                spacing: 12
                Button {
                    visible: root.page > 0 && root.page < 5
                    text: "Back"
                    onClicked: root.back()
                }
                Button {
                    visible: root.page === 1 && !root.online
                    text: scan.running ? "Looking…" : "Look again"
                    enabled2: !scan.running
                    onClicked: scan.running = true
                }
                Button {
                    visible: root.page === 5 && root.failure !== ""
                    text: "Back to the disk"
                    onClicked: root.go(2)
                }
            }
            Button {
                id: onward
                anchors { right: parent.right; bottom: parent.bottom; margins: 32 }
                visible: root.page !== 5
                primary: root.page !== 4
                danger: root.page === 4
                text: ["Begin", "Next", "Next", "Next", root.armed ? "Erase and install" : "Erase and install…", "", "Restart"][root.page]
                enabled2: root.page === 1 ? root.online : root.page === 2 ? root.disk !== null : true
                onClicked: root.next()
            }
        }

        // The text installer, should this window ever not be enough.
        Text {
            anchors { bottom: parent.bottom; horizontalCenter: parent.horizontalCenter; bottomMargin: 26 }
            text: "Ctrl+Alt+F2 for the text installer"
            color: root.a(root.ink, 0.45)
            font.family: root.sans; font.pixelSize: 13
        }

        // Keys anywhere: Enter goes on, Escape goes back.
        Item {
            id: keys
            anchors.fill: parent
            focus: true
            Component.onCompleted: forceActiveFocus()
            Keys.onReturnPressed: root.next()
            Keys.onEnterPressed: root.next()
            Keys.onEscapePressed: root.back()
        }
    }
}
