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
    property string batteryState: ""
    property real batteryWatts: -1
    property real averageWatts: -1
    property real lastPowerSample: 0
    property int remainingMinutes: -1

    function updateBatteryEstimate(parts, now) {
        batteryState = parts[12] || ""
        batteryWatts = Number(parts[10])
        const energy = Number(parts[11])
        if (batteryState !== "Discharging" || !(batteryWatts > 0)) {
            remainingMinutes = -1
            averageWatts = -1
            return
        }
        const elapsed = now - lastPowerSample
        const weight = 1 - Math.exp(-Math.max(0, elapsed) / 180000)
        averageWatts = averageWatts < 0 || elapsed < 0 || elapsed > 300000
            ? batteryWatts : averageWatts + weight * (batteryWatts - averageWatts)
        lastPowerSample = now
        remainingMinutes = energy >= 0 ? Math.round(60 * energy / averageWatts) : -1
    }
    property int uptime: 0      // секунды

    property int lastBatteryAlert: 100
    function checkBatteryAlert(discharging) {
        if (charging || bat < 0) lastBatteryAlert = 100
        if (!discharging || bat < 0 || bat > 20) return
        const threshold = bat <= 10 ? 10 : bat <= 15 ? 15 : 20
        if (threshold >= lastBatteryAlert) return
        lastBatteryAlert = threshold
        Quickshell.execDetached(["notify-send", "-a", "Kiroshi Shell", "-i", "battery-low",
                                 WidgetPrefs.label("Низкий заряд батареи", "Low battery"), WidgetPrefs.label("Осталось ", "Remaining: ") + bat + WidgetPrefs.label("% заряда.", "%.")])
    }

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
        function onBatteryOpenChanged() { if (Ui.batteryOpen) root.sample() }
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
                root.updateBatteryEstimate(parts, now)
                root.checkBatteryAlert(parts[9] === "1")
                root.uptime = Number(parts[5]) || 0
            }
        }
    }
}
