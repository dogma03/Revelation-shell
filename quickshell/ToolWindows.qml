pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.Mpris
import "DevicePolicy.js" as Policy
import "WindowOps.js" as Ops

Scope {
    id: hub
    LidSleep {}
    // The bar's privacy indicator can be hidden independently of sharing.
    readonly property var shareFeed: CaptureFeed
    property string mode: ""
    readonly property bool privateMode: WidgetPrefs.presenting || Sys.telemetry.history.locked
    onPrivateModeChanged: if (privateMode) {
        mode = ""
        if (resume.running) resume.running = false
    }
    readonly property bool corners: borders.enabled && !!WidgetPrefs.borderCorners
        && WidgetPrefs.borderWidth > 0 && !WidgetPrefs.savingPower && !WidgetPrefs.minimalBar
        && !privateMode && !mode
    // Remember only identifiers from a complete window feed, never titles.
    readonly property bool trackingApps: WidgetPrefs.backgroundTracking && !WidgetPrefs.maximumSaving && !privateMode
    property var recent: null
    // Expire records even if no more windows are opened this session.
    Timer {
        id: expiry
        property double deadline: 0
        onTriggered: if (hub.trackingApps && hub.recent)
            hub.recent = Ops.observeApps(hub.recent,windows.clients,Date.now())
    }
    onRecentChanged: {
        const closed = recent?.closed || []
        if (!closed.length) { expiry.stop(); return }
        const deadline = closed[closed.length-1].at+21600000
        if (expiry.running && expiry.deadline === deadline) return
        expiry.deadline = deadline
        expiry.interval = Math.max(1,deadline-Date.now())
        expiry.restart()
    }
    onTrackingAppsChanged: recent = trackingApps && windows.ready && !windows.failed
        ? Ops.observeApps(null,windows.clients,Date.now()) : null
    ScreenLighting {
        id: lighting
        powerPaused: displayPolicy.holdingLights
        blocked: hub.privateMode || WidgetPrefs.sessionLocked
        focusedOutput: windows.focused?.output || ""
    }
    MangoFeed {
        id: windows
        onReadyChanged: hub.recent = ready && hub.trackingApps ? Ops.observeApps(null,clients,Date.now()) : null
        onFailedChanged: hub.recent = !failed && active && ready && hub.trackingApps
            ? Ops.observeApps(null,clients,Date.now()) : null
        onClientsChanged: if (hub.trackingApps && active && ready && !failed)
            hub.recent = Ops.observeApps(hub.recent,clients,Date.now())
        requested: lighting.followFocus || Captions.needsFocus || hub.trackingApps || hub.mode === "overview" || hub.mode === "inspect" || hub.corners || router.watching
    }
    Binding { target: Captions; property: "focusedOutput"; value: windows.focused?.output || ""; when: Captions.needsFocus }
    Binding { target: MangoTags; property: "overview"; value: hub.mode === "overview" }
    WindowRouter { id: router; feed: windows; restoring: resume.running }
    BorderController { id: borders }
    // A single listener for all outputs. Never toggle or automatically resume.
    property var previousOutput: null
    Connections {
        target: Sys.volume
        function onOutputsChanged() {
            const outputs = Sys.volume.outputs
            const lost = Policy.lostHeadphones(hub.previousOutput,outputs)
            hub.previousOutput = outputs.find(o => o.selected) || (lost ? null : hub.previousOutput)
            if (!lost || WidgetPrefs.values.pauseHeadphones !== true) return
            for (const player of Mpris.players.values)
                if (player.isPlaying && player.canPause) player.pause()
        }
    }
    RefreshPolicy { id: displayPolicy; lightRunning: lighting.job.running }
    // Only at startup. A compositor-session marker also prevents duplicate
    // launches when the user reloads the shell to change its configuration.
    Timer {
        interval: 2200
        running: WidgetPrefs.settingsLoaded && windows.mango
        onTriggered: if (WidgetPrefs.restoreWorkspace && !hub.privateMode) resume.running = true
    }
    Process {
        id: resume
        command: ["python3","-I",Quickshell.shellPath("scripts/workspace.py"),"auto"]
        stdout: StdioCollector {
            onStreamFinished: {
                let result = {}
                try { result = JSON.parse(text) } catch(e) {}
                if (["skipped","busy","empty"].includes(result.status) || hub.privateMode) return
                if (result.status === "restored" && result.placed === result.count) return
                const label = result.status === "restored"
                    ? WidgetPrefs.label("Окон восстановлено · ","Windows restored · ")+result.placed+" / "+result.count
                    : WidgetPrefs.label("Не удалось восстановить окна","Could not restore workspace")
                Quickshell.execDetached(["notify-send","-a","Revelation Shell","--",label])
            }
        }
    }
    TypingTools { id: typing; blocked: hub.privateMode }
    function open(action) {
        if (action === "release") {
            if (mode === "hold") mode = ""
            return "ok"
        }
        if (action === "close") { mode = ""; return "ok" }
        if (action === "pause:status") return IdlePause.label || "off"
        if (action.startsWith("pause:")) return IdlePause.start(action.slice(6))
        if (action.startsWith("clear:")) return Sys.telemetry.history.clear(action.slice(6)) ? "pending" : "failed"
        if (action.startsWith("cleared:")) return Sys.telemetry.history.clearStatus(action.slice(8))
        if (privateMode) return "private"
        if (action === "captions") { Captions.toggle(); return "ok" }
        if (action === "correct") return typing.correct()
        if (!["scan","edit","scroll","color","lens","hold","inspect","overview","activity"].includes(action)) return "invalid"
        if (["inspect","overview"].includes(action) && !windows.mango) return "no-mango"
        if (action === "activity" && !WidgetPrefs.activityTracking) return "no-history"
        if (mode === action) {
            if (mode !== "hold") mode = ""
            return "ok"
        }
        WidgetPrefs.interaction("tools")
        Ui.closeAll()
        mode = ""
        mode = action
        if (mode === "activity") Sys.telemetry.sample()
        return "ok"
    }
    IpcHandler {
        target: "kiroshiTools"
        function run(action: string): string { return hub.open(action) }
        function comparison(action: string): string {
            const t = Sys.telemetry
            return t.trial.command(action,t.batteryWatts,t.measurable)
        }
        function keyboardLight(action: string): string { return lighting.status(action) }
        function captions(action: string): string { return Captions.request(action) }
        function memoryGrowth(): string {
            const t = Sys.telemetry
            return JSON.stringify({enabled:t.watchMemory,stats:t.watchMemory && !hub.privateMode ? t.growth : null})
        }
        function temperatures(): string { return Sys.telemetry.heat.snapshot() }
        function recentApps(): string {
            if (!hub.trackingApps || !windows.ready || windows.failed || !hub.recent) return "null"
            const now = Date.now()
            return JSON.stringify({ open:hub.recent.open,
                closed:hub.recent.closed.filter(r => r.at <= now && now-r.at < 21600000) })
        }
        function barStatus(): string {
            if (Sys.telemetry.history.locked) return "locked"
            if (!Ui.barsReady()) return "missing"
            return "ok " + Quickshell.processId + " " + (WidgetPrefs.values._barTrial?.token || "-")
        }
        function lockChanged(locked: bool): void { Sys.telemetry.history.locked = locked }
    }
    // Keep IPC ready without compiling the image editor or overview at login.
    component ToolView: BoundComponent {
        id: view
        Connections {
            target: view.item
            function onDismissed() { hub.mode = "" }
        }
    }
    LazyLoader {
        active: ["scan","edit","scroll","color","lens","hold"].includes(hub.mode)
        component: ToolView {
            source: "ScreenTool.qml"
            property string mode: hub.mode
        }
    }
    LazyLoader {
        active: hub.mode === "overview" || hub.mode === "activity"
        component: ToolView {
            source: "ToolBoard.qml"
            property var feed: windows
            property bool activity: hub.mode === "activity"
        }
    }
    Variants {
        model: hub.mode === "inspect" ? Quickshell.screens : []
        delegate: ToolView {
            source: "WindowProbe.qml"
            required property var modelData
            property var feed: windows
        }
    }
    Variants {
        model: hub.corners && windows.focused && !windows.focused.full ? [0,1,2,3] : []
        delegate: FrameCorner { client: windows.focused; ink: borders.focusInk }
    }
    Variants {
        model: WidgetPrefs.edgeWave ? WidgetPrefs.uncoveredScreens : []
        delegate: EdgeWave {}
    }
}
