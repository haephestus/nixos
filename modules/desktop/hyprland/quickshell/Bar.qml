import Quickshell
import Quickshell.Wayland
import Quickshell.Io
import Quickshell.Hyprland
import QtQuick

PanelWindow {
    id: bar

    // Palette
    property color colFg: "#c0caf5"
    property color colMuted: "#6c7399"
    property color colCyan: "#0db9d7"
    property color colBlue: "#7aa2f7"
    property color colYellow: "#e0af68"
    property color colRed: "#f7768e"
    property string fontFamily: "DaddyTimeMono Nerd Font"

    // Scale against a 1366px-wide reference: at that width everything is
    // 0.7x the old bar (14px font -> 10px, 40px height -> 28px). Wider
    // monitors scale up, narrower ones bottom out at 0.6x.
    property real uiScale: Math.max(
        0.6,
        Math.min(1.2, (screen ? screen.width : 1366) / 1366 * 0.7)
    )
    property int barHeight: Math.round(40 * uiScale)
    property int fontSize: Math.max(9, Math.round(14 * uiScale))

    // Live system data
    property int cpuUsage: 0
    property int memUsage: 0
    property string netState: "offline"
    property var lastCpu: null

    // Follow the focused monitor.
    screen: Quickshell.screens.find(s => s.name === Hyprland.focusedMonitor?.name) ?? Quickshell.screens[0]

    // Passive overlay: never take keyboard focus.
    focusable: false

    // See-through: the window itself has no background, only glyphs.
    color: "transparent"

    anchors {
        top: true
        left: true
        right: true
    }

    implicitHeight: barHeight
    exclusiveZone: barHeight

    // Hot reload with an explicit `screen` segfaults on Quickshell 0.3.x.
    // Restart quickshell after editing config files instead.
    Component.onCompleted: {
        Quickshell.watchFiles = false
        statsProc.running = true
    }

    Process {
        id: statsProc
        command: ["sh", Quickshell.shellPath("system-stats.sh")]
        stdout: SplitParser {
            onRead: line => bar.parseLine(line)
        }
    }

    Timer {
        interval: 2000
        running: true
        repeat: true
        onTriggered: statsProc.running = true
    }

    function parseLine(line) {
        const p = line.trim().split(/\s+/)

        if (p[0] === "cpu" && p.length >= 9) {
            const v = p.slice(1, 9).map(Number)
            const idle = v[3] + v[4]
            const total = v.reduce((a, b) => a + b, 0)

            if (lastCpu !== null && total > lastCpu.total) {
                const dIdle = idle - lastCpu.idle
                const dTotal = total - lastCpu.total
                cpuUsage = Math.max(
                    0,
                    Math.min(100, Math.round(100 * (1 - dIdle / dTotal)))
                )
            }

            lastCpu = { idle: idle, total: total }
        } else if (p[0] === "mem" && p.length >= 3) {
            const total = Number(p[1])
            const avail = Number(p[2])

            if (total > 0) {
                memUsage = Math.max(
                    0,
                    Math.min(100, Math.round(100 * (total - avail) / total))
                )
            }
        } else if (p[0] === "net" && p.length >= 2) {
            netState = p[1]
        }
    }

    Item {
        anchors.fill: parent

        // Current workspace only.
        Text {
            anchors.left: parent.left
            anchors.leftMargin: Math.round(12 * bar.uiScale)
            anchors.verticalCenter: parent.verticalCenter

            text: String(Hyprland.focusedWorkspace?.id ?? 1)
            color: bar.colCyan
            font {
                family: bar.fontFamily
                pixelSize: bar.fontSize
                bold: true
            }
            style: Text.Outline
            styleColor: "#99000000"
        }

        // True screen-centre, independent of the left/right group widths.
        Text {
            id: clock
            anchors.centerIn: parent

            color: bar.colFg
            font {
                family: bar.fontFamily
                pixelSize: bar.fontSize
                bold: true
            }
            style: Text.Outline
            styleColor: "#99000000"

            Timer {
                interval: 1000
                running: true
                repeat: true
                onTriggered: clock.text = Qt.formatTime(new Date(), "HH:mm")
            }

            Component.onCompleted: clock.text = Qt.formatTime(new Date(), "HH:mm")
        }

        Row {
            anchors.right: parent.right
            anchors.rightMargin: Math.round(12 * bar.uiScale)
            anchors.verticalCenter: parent.verticalCenter
            spacing: Math.round(10 * bar.uiScale)

            Text {
                text: "cpu " + bar.cpuUsage + "%"
                color: bar.colYellow
                font {
                    family: bar.fontFamily
                    pixelSize: bar.fontSize
                    bold: true
                }
                style: Text.Outline
                styleColor: "#99000000"
            }

            Rectangle {
                width: 1
                height: bar.fontSize
                color: bar.colMuted
                opacity: 0.6
                anchors.verticalCenter: parent.verticalCenter
            }

            Text {
                text: "mem " + bar.memUsage + "%"
                color: bar.colCyan
                font {
                    family: bar.fontFamily
                    pixelSize: bar.fontSize
                    bold: true
                }
                style: Text.Outline
                styleColor: "#99000000"
            }

            Rectangle {
                width: 1
                height: bar.fontSize
                color: bar.colMuted
                opacity: 0.6
                anchors.verticalCenter: parent.verticalCenter
            }

            Text {
                text: "net " + bar.netState
                color: bar.netState === "offline" ? bar.colRed : bar.colBlue
                font {
                    family: bar.fontFamily
                    pixelSize: bar.fontSize
                    bold: true
                }
                style: Text.Outline
                styleColor: "#99000000"
            }
        }
    }
}
