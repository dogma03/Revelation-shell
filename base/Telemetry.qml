import QtQuick
import Quickshell
import Quickshell.Io

// Живые метрики: CPU / MEM / батарея.
QtObject {
    id: root

    property var cpuHistory: []
    property var outgoing: [-1, -1, -1]
    property bool haveBaseline: false
    property int cpu: 0
    property int mem: 0
    property int bat: -1        // -1 = батареи нет
    property bool charging: false
    property int uptime: 0      // секунды

    readonly property Timer cadence: Timer {
        interval: 1000 * Math.max(1, WidgetPrefs.interval(Ui.sysOpen ? Theme.telemetryPanelInterval : Theme.telemetryInterval, Ui.sysOpen))
        running: root.worker.running
        repeat: true
        onTriggered: root.sample()
    }

    function sample() {
        if (worker.running) worker.write(WidgetFeeds.sampling ? "sample widgets\n" : "sample\n")
    }

    readonly property Connections panelState: Connections {
        target: Ui
        function onSysOpenChanged() {
            if (Ui.sysOpen) root.sample()
        }
    }

    readonly property Process worker: Process {
        command: [Quickshell.shellPath("kiroshi-telemetry"), "--on-request"]
        stdinEnabled: true
        running: true
        stdout: SplitParser {
            onRead: line => {
                if (line.startsWith("widgets ")) {
                    try { WidgetFeeds.receive(JSON.parse(line.slice(8))) }
                    catch (e) { console.warn("Kiroshi: неверные данные виджетов", e) }
                    return
                }
                const parts = line.trim().split(/\s+/)
                if (parts.length < 6 || parts[0] !== "telemetry")
                    return
                root.cpu = Number(parts[1]) || 0
                const now = Date.now()
                if (root.haveBaseline) {
                    root.cpuHistory = root.cpuHistory.filter(point => point[0] >= now - 120000 && point[0] <= now)
                        .concat([[now, root.cpu]])
                }
                root.haveBaseline = true
                root.outgoing = parts.length >= 9 ? parts.slice(6, 9).map(Number) : [-1, -1, -1]
                root.mem = Number(parts[2]) || 0
                root.bat = Number(parts[3])
                root.charging = parts[4] === "1"
                root.uptime = Number(parts[5]) || 0
            }
        }
    }
}
