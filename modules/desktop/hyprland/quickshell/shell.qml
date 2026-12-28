//@ pragma UseQApplication
import Quickshell
import Quickshell.Io

ShellRoot {
    id: root

    property bool shown: false
    property bool bindsShown: false
    property bool wifiShown: false

    Bar {}
    Dashboard {
        shown: root.shown
    }
    Keybinds {
        shown: root.bindsShown
    }
    Wifi {
        shown: root.wifiShown
    }

    IpcHandler {
        target: "dashboard"

        function toggle() {
            root.bindsShown = false
            root.wifiShown = false
            root.shown = !root.shown
        }
    }

    IpcHandler {
        target: "keybinds"

        function toggle() {
            root.shown = false
            root.wifiShown = false
            root.bindsShown = !root.bindsShown
        }
    }

    IpcHandler {
        target: "wifi"

        function toggle() {
            root.shown = false
            root.bindsShown = false
            root.wifiShown = !root.wifiShown
        }
    }
}
