import QtQuick
import Quickshell
import Quickshell.Io
import "DevicePolicy.js" as Policy

// Живые метрики: CPU / MEM / батарея.
QtObject {
    id: root

    readonly property MouseCharge mouse: MouseCharge { automatic: true }
    readonly property bool watchBacklight: history.connected && !WidgetPrefs.sessionLocked && WidgetPrefs.ascii("asciiBrightness")
    property string backlightDevice: ""
    onWatchBacklightChanged: {
        if (!watchBacklight) backlightDevice = ""
        if (history.connected) worker.write(watchBacklight ? "backlight on\n" : "backlight off\n")
    }
    readonly property bool chartCpu: WidgetPrefs.enabled("cpu")
    readonly property bool countPackets: WidgetPrefs.enabled("packets")
    property var cpuHistory: []
    onChartCpuChanged: if (!chartCpu) cpuHistory = []
    onCountPacketsChanged: if (!countPackets) outgoing = [-1, -1, -1]
    property var processes: []
    property var directCameras: []
    readonly property bool showTasks: WidgetPrefs.enabled("processes") && !history.locked
    readonly property bool showCameras: WidgetPrefs.privacyIndicator && WidgetPrefs.moduleAssigned("privacy") && !history.locked
    readonly property string taskRequest: (showTasks ? WidgetPrefs.processSort : "off") + (showCameras ? " camera" : "")
    onTaskRequestChanged: {
        if (!showTasks) processes = []
        if (!showCameras) directCameras = []
        if (history.connected) worker.write("tasks "+taskRequest+"\n")
    }
    readonly property bool watchMemory: history.connected && WidgetPrefs.memoryTracking && !history.locked && !WidgetPrefs.presenting
    property var growth: null
    onWatchMemoryChanged: if (!watchMemory) {
        growth = null
        if (history.connected) worker.write("growth off\n")
    }
    readonly property Timer memoryClock: Timer {
        interval: 300000
        running: root.watchMemory
        repeat: true
        triggeredOnStart: true
        onTriggered: root.worker.write("growth\n")
    }

    readonly property Timer taskClock: Timer {
        running: root.history.connected && (root.showTasks || root.showCameras)
        interval: 1000 * WidgetPrefs.interval(4,false)
        repeat: true
        onTriggered: root.worker.write("tasks "+root.taskRequest+"\n")
    }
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
    property int chargeLimit: 100
    property int chargeMinutes: -1
    property real chargeRate: -1
    property double lastCharge: 0
    property real batteryHealth: -1
    property int cycles: -1
    property real fullCapacity: -1
    property real designCapacity: -1
    property string capacityUnit: "-"
    property int externalPower: -1
    readonly property SessionHistory history: SessionHistory {
        onRequestSample: root.sample()
        onLockedChanged: {
            WidgetPrefs.sessionLocked = locked
            if (!locked) root.sample()
        }
        onCommand: line => root.worker.write("history " + line + "\n")
    }

    readonly property bool measurable: batteryState === "Discharging" && externalPower !== 1
        && batteryWatts > 0 && Number.isFinite(batteryWatts)
    readonly property PowerTrial trial: PowerTrial {
        connected: root.history.connected
        locked: root.history.locked
        onRequestSample: root.sample()
    }
    readonly property DeviceHeat heat: DeviceHeat {
        connected: root.history.connected
        onRequested: root.worker.write("thermal\n")
        onWarning: (kind, label, degrees) => {
            const title = WidgetPrefs.label("Высокая температура ","High temperature · ") + kind.toUpperCase()
            Quickshell.execDetached(["notify-send","-a","Revelation Shell","-i","dialog-warning",
                                     "--",title,label+" · "+degrees+" °C"])
        }
    }

    function updateBatteryEstimate(parts, now) {
        batteryState = parts[12] || ""
        batteryHealth = Number(parts[13] ?? -1)
        cycles = Number(parts[14] ?? -1)
        fullCapacity = Number(parts[15] ?? -1)
        designCapacity = Number(parts[16] ?? -1)
        capacityUnit = parts[17] || "-"
        externalPower = Number(parts[18] ?? -1)
        batteryWatts = Number(parts[10])
        const energy = Number(parts[11])
        chargeLimit = Number(parts[19]) || 100
        if (batteryState === "Charging" && batteryWatts > 0 && externalPower !== 0) {
            const elapsedMs = now-lastCharge
            const k = 1-Math.exp(-Math.max(0,elapsedMs)/90000)
            chargeRate = chargeRate < 0 || elapsedMs < 0 || elapsedMs > 180000
                ? batteryWatts : chargeRate+k*(batteryWatts-chargeRate)
            lastCharge = now
        } else chargeRate = -1
        chargeMinutes = Policy.chargeTime(batteryState,bat,chargeLimit,energy,Number(parts[20]),chargeRate)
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
        Quickshell.execDetached(["notify-send", "-a", "Revelation Shell", "-i", "battery-low",
                                 WidgetPrefs.label("Низкий заряд батареи", "Low battery"), WidgetPrefs.label("Осталось ", "Remaining: ") + bat + WidgetPrefs.label("% заряда.", "%.")])
    }

    readonly property Timer cadence: Timer {
        readonly property bool fast: Ui.sysOpen && !root.history.locked
        interval: 1000 * Math.max(1, WidgetPrefs.interval(fast ? Theme.telemetryPanelInterval
            : WidgetPrefs.enabled("ioMap") ? Math.min(2,Theme.telemetryInterval) : Theme.telemetryInterval, fast))
        running: root.worker.running
        repeat: true
        onTriggered: root.sample()
    }

    readonly property string sampleRequest: "sample basic" + (countPackets ? " packets" : "") + WidgetFeeds.metrics
    function sample() {
        // The panel, periodic timer and stall monitor may request the same tick.
        Qt.callLater(sendSample)
    }
    function sendSample() {
        if (worker.running) worker.write(sampleRequest + "\n")
    }

    readonly property string panelAction: !history.diagnosing ? ""
        : Ui.wallpaperOpen ? "chooser" : Ui.launcherOpen ? "launcher" : Ui.calendarOpen ? "calendar"
        : Ui.notifyOpen ? "notify" : Ui.wifiOpen ? "wifi" : Ui.btOpen ? "bluetooth"
        : Ui.batteryOpen ? "battery" : Ui.audioOpen ? "audio" : Ui.mediaScreen ? "media"
        : Ui.powerOpen ? "power" : Ui.sysOpen ? "system" : Ui.captureOpen ? "capture" : ""
    onPanelActionChanged: if (panelAction) history.mark(panelAction)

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
        onStarted: {
            root.history.connected = true
            if (root.showTasks || root.showCameras) write("tasks "+root.taskRequest+"\n")
        }
        onExited: root.history.connected = false
        stdout: SplitParser {
            onRead: line => {
                if (line.startsWith("backlight ")) {
                    const name = line.slice(10)
                    root.backlightDevice = root.watchBacklight && /^[a-zA-Z0-9_:+-][a-zA-Z0-9_.:+-]*$/.test(name)
                        ? "/sys/class/backlight/" + name : ""
                    return
                }
                if (line.startsWith("growth ")) {
                    if (root.watchMemory) {
                        try { root.growth = JSON.parse(line.slice(7)) }
                        catch(e) { root.growth = null }
                    }
                    return
                }
                if (line.startsWith("thermal ")) {
                    try { root.heat.receive(JSON.parse(line.slice(8))) }
                    catch(e) { console.warn("Revelation: invalid thermal sample") }
                    return
                }
                if (line.startsWith("history ")) {
                    root.history.receive(line.slice(8))
                    return
                }
                if (line.startsWith("tasks ")) {
                    try {
                        const data = JSON.parse(line.slice(6))
                        if (root.showTasks) root.processes = data.apps
                        if (root.showCameras) root.directCameras = data.cameras
                    } catch(e) { console.warn("Revelation: invalid task sample") }
                    return
                }
                if (line.startsWith("widgets ")) {
                    try { WidgetFeeds.receive(JSON.parse(line.slice(8))) }
                    catch (e) { console.warn("Revelation: неверные данные виджетов", e) }
                    return
                }
                const parts = line.trim().split(/\s+/)
                if (parts.length < 6 || parts[0] !== "telemetry")
                    return
                root.cpu = Number(parts[1]) || 0
                const now = Date.now()
                if (root.chartCpu && root.haveBaseline) {
                    root.cpuHistory = root.cpuHistory.filter(point => point[0] >= now - 120000 && point[0] <= now)
                        .concat([[now, root.cpu]])
                }
                root.haveBaseline = true
                if (root.countPackets && parts.length >= 9)
                    root.outgoing = [Number(parts[6]), Number(parts[7]), Number(parts[8])]
                root.mem = Number(parts[2]) || 0
                root.bat = Number(parts[3])
                root.charging = parts[4] === "1"
                root.updateBatteryEstimate(parts, now)
                if (root.trial.running) root.trial.measure(now,root.batteryWatts,root.measurable)
                root.checkBatteryAlert(parts[9] === "1")
                root.history.sampleLoad(now,root.cpu,root.mem)
                root.history.sampleWear(now,root.batteryHealth,root.cycles,root.fullCapacity,root.designCapacity,root.capacityUnit)
                root.history.sample(now, root.bat, parts[9] === "1" ? root.batteryWatts : -1)
                root.uptime = Number(parts[5]) || 0
            }
        }
    }
}
