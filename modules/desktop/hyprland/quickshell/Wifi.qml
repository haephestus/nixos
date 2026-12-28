import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Hyprland

Item {
    id: root

    property bool shown: false
    property alias passInput: passwordField
    property bool wifiEnabled: false
    property string wifiDevice: ""
    property string status: ""
    property string lastError: ""
    property string activeSsid: ""
    property string pendingSsid: ""
    property string attemptedSsid: ""
    property bool trySaved: false
    property bool busy: false
    property var networks: []
    property var scanBuffer: []

    function refresh() {
        if (root.busy)
            return

        root.wifiDevice = ""
        root.scanBuffer = []
        root.lastError = ""

        radioProc.exec(["nmcli", "-t", "-f", "WIFI", "radio"])
        deviceProc.exec([
            "nmcli", "-t", "-f", "DEVICE,TYPE,STATE", "device", "status"
        ])
        scanProc.exec([
            "nmcli", "-t", "-f", "IN-USE,SSID,SIGNAL,SECURITY",
            "device", "wifi", "list", "--rescan", "yes"
        ])
    }

    function doConnect(ssid, psk, savedFirst) {
        if (root.busy)
            return

        root.busy = true
        root.pendingSsid = ""
        root.attemptedSsid = ssid
        root.trySaved = savedFirst
        root.lastError = ""
        root.status = "connecting to " + ssid + "…"

        const cmd = ["nmcli", "device", "wifi", "connect", ssid]
        if (psk.length > 0)
            cmd.push("password", psk)

        connectProc.exec(cmd)
    }

    function requestConnect(net) {
        if (net.active) {
            root.disconnect()
        } else {
            // Saved profiles connect without a prompt. Only ask for a
            // password if nmcli reports that secrets are required.
            root.doConnect(net.ssid, "", net.security !== "")
        }
    }

    function disconnect() {
        if (root.busy || root.wifiDevice === "")
            return

        root.busy = true
        root.status = "disconnecting " + root.activeSsid + "…"
        disconnectProc.exec([
            "nmcli", "device", "disconnect", root.wifiDevice
        ])
    }

    function toggleRadio() {
        if (root.busy)
            return

        root.busy = true
        root.status = "toggling wifi radio…"
        toggleProc.exec(["nmcli", "radio", "wifi", "toggle"])
    }

    Process {
        id: radioProc

        stdout: SplitParser {
            onRead: data => {
                const v = data.trim()
                if (v.length > 0)
                    root.wifiEnabled = v === "enabled"
            }
        }
    }

    Process {
        id: deviceProc

        stdout: SplitParser {
            onRead: data => {
                const p = data.trim().split(":")
                if (p.length >= 3 && p[1] === "wifi")
                    root.wifiDevice = p[0]
            }
        }
    }

    Process {
        id: scanProc

        stdout: SplitParser {
            onRead: data => {
                const p = data.trim().split(":")
                if (p.length < 3)
                    return

                const ssid = p[1].trim()
                if (ssid === "")
                    return

                const sec = p.slice(3).join(":").trim()
                const active = p[0].trim() === "*"

                root.scanBuffer.push({
                    ssid: ssid,
                    signal: parseInt(p[2], 10) || 0,
                    security: sec === "--" ? "" : sec,
                    active: active
                })

                if (active)
                    root.activeSsid = ssid
            }
        }

        stderr: StdioCollector {
            onStreamFinished: {
                const e = this.text.trim()
                if (e.length > 0)
                    root.lastError = e
            }
        }

        onExited: code => {
            if (code === 0) {
                const seen = {}
                const unique = []

                root.scanBuffer
                    .slice()
                    .sort((a, b) => b.signal - a.signal)
                    .forEach(n => {
                        if (!seen[n.ssid]) {
                            seen[n.ssid] = true
                            unique.push(n)
                        }
                    })

                root.networks = unique

                if (!unique.some(n => n.active))
                    root.activeSsid = ""

                root.status = unique.length
                    ? unique.length + " networks in range"
                    : "no networks in range"
            }

            root.scanBuffer = []
        }
    }

    Process {
        id: toggleProc

        stderr: StdioCollector {
            onStreamFinished: {
                const e = this.text.trim()
                if (e.length > 0)
                    root.lastError = e
            }
        }

        onExited: code => {
            root.busy = false
            root.status = code === 0 ? "radio toggled" : "radio toggle failed"
            root.refresh()
        }
    }

    Process {
        id: connectProc

        stderr: StdioCollector {
            onStreamFinished: {
                const e = this.text.trim()
                if (e.length > 0)
                    root.lastError = e
            }
        }

        onExited: code => {
            root.busy = false

            if (code !== 0 && root.trySaved) {
                root.trySaved = false
                root.pendingSsid = root.attemptedSsid
                root.status = "password for " + root.attemptedSsid
                return
            }

            root.passInput.text = ""
            root.status = code === 0 ? "connected" : "connect failed"
            root.refresh()
        }
    }

    Process {
        id: disconnectProc

        onExited: code => {
            root.busy = false
            root.status = code === 0 ? "disconnected" : "disconnect failed"
            root.refresh()
        }
    }

    Timer {
        interval: 6000
        running: root.shown && !root.busy
        repeat: true
        onTriggered: root.refresh()
    }

    onShownChanged: {
        if (root.shown) {
            root.pendingSsid = ""
            root.passInput.text = ""
            root.lastError = ""
            root.status = "scanning…"
            root.refresh()
        }
    }

    PanelWindow {
        id: win

        visible: root.shown
        screen: Quickshell.screens.find(
            s => s.name === Hyprland.focusedMonitor?.name
        ) ?? Quickshell.screens[0]

        anchors {
            right: true
            top: true
            bottom: true
        }

        implicitWidth: 380
        color: "transparent"

        WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive

        Rectangle {
            anchors.fill: parent
            anchors.margins: 8

            focus: win.visible
            Keys.onEscapePressed: root.shown = false

            radius: 12
            color: "#ee1a1b26"
            border.color: "#557aa2f7"
            border.width: 1

            ColumnLayout {
                anchors.fill: parent
                anchors.margins: 18
                spacing: 10

                Text {
                    Layout.fillWidth: true

                    color: "#c0caf5"
                    font.pixelSize: 16
                    font.bold: true
                    text: "wifi"
                }

                Rectangle {
                    Layout.fillWidth: true
                    height: 1
                    color: "#337aa2f7"
                }

                Text {
                    Layout.fillWidth: true

                    color: "#a9b1d6"
                    wrapMode: Text.WordWrap
                    text: root.status
                }

                Text {
                    Layout.fillWidth: true
                    visible: root.lastError !== ""

                    color: "#f7768e"
                    wrapMode: Text.WordWrap
                    font.pixelSize: 11
                    text: root.lastError
                }

                // Radio-off state: the only way back is this button.
                Rectangle {
                    Layout.fillWidth: true
                    visible: !root.wifiEnabled
                    height: 36
                    radius: 6
                    color: maToggle.pressed ? "#557aa2f7" : "#22242036"
                    border.color: "#447aa2f7"

                    Text {
                        anchors.centerIn: parent
                        color: "#c0caf5"
                        text: root.busy ? "working…" : "enable wifi"
                    }

                    MouseArea {
                        id: maToggle
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.toggleRadio()
                    }
                }

                Text {
                    Layout.fillWidth: true
                    visible: !root.wifiEnabled

                    color: "#565f89"
                    font.pixelSize: 11
                    text: "wifi radio is off — enable it to scan for networks"
                }

                // Connected network + controls.
                RowLayout {
                    Layout.fillWidth: true
                    visible: root.wifiEnabled
                    spacing: 8

                    Text {
                        Layout.fillWidth: true
                        elide: Text.ElideRight

                        color: root.activeSsid ? "#7dcfff" : "#565f89"
                        text: root.activeSsid
                            ? "connected: " + root.activeSsid
                            : "not connected"
                    }

                    Rectangle {
                        visible: root.activeSsid !== ""
                        width: 58
                        height: 24
                        radius: 5
                        color: maDisc.pressed ? "#557aa2f7" : "#22242036"
                        border.color: "#447aa2f7"

                        Text {
                            anchors.centerIn: parent
                            color: "#c0caf5"
                            font.pixelSize: 11
                            text: "disconnect"
                        }

                        MouseArea {
                            id: maDisc
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.disconnect()
                        }
                    }
                }

                RowLayout {
                    Layout.fillWidth: true
                    visible: root.wifiEnabled
                    spacing: 8

                    Text {
                        Layout.fillWidth: true
                        color: "#565f89"
                        font.pixelSize: 11
                        text: "select a network to connect"
                    }

                    Rectangle {
                        width: 50
                        height: 24
                        radius: 5
                        color: maRescan.pressed ? "#557aa2f7" : "#22242036"
                        border.color: "#447aa2f7"

                        Text {
                            anchors.centerIn: parent
                            color: "#c0caf5"
                            font.pixelSize: 11
                            text: "rescan"
                        }

                        MouseArea {
                            id: maRescan
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.refresh()
                        }
                    }
                }

                ListView {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    visible: root.wifiEnabled

                    clip: true
                    spacing: 4
                    model: root.networks

                    delegate: Rectangle {
                        width: ListView.view.width
                        height: 40
                        radius: 6

                        color: modelData.active
                            ? "#333473a5"
                            : "#22242036"
                        border.color: "#337aa2f7"

                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 8
                            anchors.rightMargin: 8
                            spacing: 8

                            ColumnLayout {
                                Layout.fillWidth: true
                                spacing: 0

                                Text {
                                    Layout.fillWidth: true
                                    elide: Text.ElideRight
                                    color: modelData.active ? "#7dcfff" : "#c0caf5"
                                    text: modelData.ssid
                                }

                                Text {
                                    Layout.fillWidth: true
                                    elide: Text.ElideRight
                                    color: "#565f89"
                                    font.pixelSize: 10
                                    text: modelData.security
                                        ? modelData.security
                                        : "open network"
                                }
                            }

                            Text {
                                color: modelData.signal > 50 ? "#9ece6a"
                                    : (modelData.signal > 25 ? "#e0af68" : "#f7768e")
                                font.pixelSize: 11
                                text: modelData.signal + "%"
                            }

                            Rectangle {
                                width: 52
                                height: 24
                                radius: 5
                                color: maNet.pressed ? "#557aa2f7" : "#22242036"
                                border.color: "#447aa2f7"

                                Text {
                                    anchors.centerIn: parent
                                    color: "#c0caf5"
                                    font.pixelSize: 11
                                    text: modelData.active ? "leave" : "join"
                                }

                                MouseArea {
                                    id: maNet
                                    anchors.fill: parent
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: root.requestConnect(modelData)
                                }
                            }
                        }
                    }
                }

                // Password prompt for a secured, unsaved network.
                Rectangle {
                    Layout.fillWidth: true
                    visible: root.pendingSsid !== ""
                    height: 34
                    radius: 6
                    color: "#22242036"
                    border.color: "#447aa2f7"

                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        anchors.left: parent.left
                        anchors.leftMargin: 8

                        visible: passwordField.text === ""
                        color: "#565f89"
                        text: "password for " + root.pendingSsid
                    }

                    TextInput {
                        id: passwordField
                        anchors.fill: parent
                        anchors.margins: 8

                        echoMode: TextInput.Password
                        focus: root.pendingSsid !== ""
                        color: "#c0caf5"
                        onAccepted: root.doConnect(root.pendingSsid, text, false)

                        Keys.onEscapePressed: {
                            root.pendingSsid = ""
                            passwordField.text = ""
                        }
                    }
                }

                RowLayout {
                    Layout.fillWidth: true
                    visible: root.pendingSsid !== ""
                    spacing: 8

                    Rectangle {
                        Layout.fillWidth: true
                        height: 26
                        radius: 5
                        color: maCancel.pressed ? "#557aa2f7" : "#22242036"
                        border.color: "#447aa2f7"

                        Text {
                            anchors.centerIn: parent
                            color: "#c0caf5"
                            font.pixelSize: 11
                            text: "cancel"
                        }

                        MouseArea {
                            id: maCancel
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                root.pendingSsid = ""
                                passwordField.text = ""
                            }
                        }
                    }

                    Rectangle {
                        Layout.fillWidth: true
                        height: 26
                        radius: 5
                        color: maJoin.pressed ? "#557aa2f7" : "#22242036"
                        border.color: "#447aa2f7"

                        Text {
                            anchors.centerIn: parent
                            color: "#c0caf5"
                            font.pixelSize: 11
                            text: "connect"
                        }

                        MouseArea {
                            id: maJoin
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.doConnect(
                                root.pendingSsid, passwordField.text, false
                            )
                        }
                    }
                }

                Text {
                    Layout.fillWidth: true
                    color: "#565f89"
                    font.pixelSize: 11
                    text: "Super+W to close"
                }
            }
        }
    }
}
