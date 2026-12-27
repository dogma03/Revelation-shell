pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.Pipewire

QtObject {
    id: feeds
    property var sample: ({})
    property var disks: []
    property var traffic: []
    readonly property bool needsDisk: WidgetPrefs.enabled("disk") || WidgetPrefs.enabled("ioMap")
    readonly property bool needsNet: WidgetPrefs.enabled("radar")
    readonly property string metrics: (needsDisk ? " disk" : "") + (needsNet ? " net" : "")
        + (WidgetPrefs.enabled("heat") ? " temps" : "") + (WidgetPrefs.enabled("topology") ? " route" : "")
    onNeedsDiskChanged: if (!needsDisk) disks = []
    onNeedsNetChanged: if (!needsNet) traffic = []
    onMetricsChanged: if (!metrics) sample = ({})
    function receive(data) {
        if (!metrics) return // a final frame may arrive after a screen was covered
        sample = data
        if (needsDisk && data.disk) disks = disks.slice(-23).concat([data.disk])
        if (needsNet && data.net) traffic = traffic.slice(-5).concat([data.net])
    }
    readonly property var captureLinks: !WidgetPrefs.sessionLocked && WidgetPrefs.conditional("mic") && WidgetPrefs.moduleAssigned("mic")
        ? Pipewire.links.values.filter(link => link.target?.type === PwNodeType.AudioInStream
            && (link.source?.type === PwNodeType.AudioSource || link.source?.type === PwNodeType.AudioDuplex)) : []
    readonly property PwObjectTracker captureTracker: PwObjectTracker { objects: feeds.captureLinks }
    readonly property bool recording: captureLinks.some(link => link.state === PwLinkState.Active)
    property var storage: null
    readonly property Timer storageTimer: Timer {
        running: WidgetPrefs.enabled("storage")
        repeat: true
        triggeredOnStart: true
        interval: WidgetPrefs.savingPower ? 300000 : 60000
        onTriggered: if (!feeds.storageCheck.running) feeds.storageCheck.running = true
    }
    readonly property Process storageCheck: Process {
        command: ["df", "-B1", "--output=size,avail", "--", Quickshell.env("HOME")]
        stdout: StdioCollector {
            onStreamFinished: {
                const match = text.trim().match(/(\d+)\s+(\d+)$/)
                feeds.storage = match && Number(match[1]) > 0
                    ? { total: Number(match[1]), free: Number(match[2]) } : null
            }
        }
        onExited: code => { if (code !== 0) feeds.storage = null }
    }
    property int pendingUpdates: -1
    property string updateError: ""
    // Resuming an occluded screen must not repeatedly sync package databases.
    property double lastUpdateCheck: 0
    readonly property bool wantsUpdates: !WidgetPrefs.maximumSaving && !WidgetPrefs.sessionLocked && (WidgetPrefs.enabled("updates")
        || (WidgetPrefs.moduleAssigned("updates") && (!WidgetPrefs.minimalBar || WidgetPrefs.conditional("updates"))))
    function nextCheck() {
        if (!wantsUpdates) { updateTimer.stop(); return }
        const elapsed = Date.now() - lastUpdateCheck
        const period = WidgetPrefs.savingPower ? 7200000 : 3600000
        updateTimer.interval = elapsed < 0 ? 1 : Math.max(1,period-elapsed)
        updateTimer.restart()
    }
    onWantsUpdatesChanged: Qt.callLater(nextCheck)
    readonly property Timer updateTimer: Timer {
        onTriggered: {
            if (!feeds.wantsUpdates) return
            feeds.lastUpdateCheck = Date.now()
            if (!feeds.updateCheck.running) {
                feeds.updateError = ""
                feeds.updateCheck.running = true
            }
            feeds.nextCheck()
        }
    }
    readonly property Process updateCheck: Process {
        command: ["bash", Quickshell.shellPath("scripts/count-updates.sh")]
        stdout: SplitParser {
            onRead: line => {
                if (/^\d+$/.test(line)) feeds.pendingUpdates = Number(line)
                else feeds.updateError = line === "missing" ? "missing" : "error"
            }
        }
        onExited: code => { if (code !== 0) feeds.updateError = "error" }
    }
    // One opt-in echo request per interval, regardless of monitor count.
    readonly property string pingTarget: WidgetPrefs.pingEnabled && WidgetPrefs.enabled("latency")
        ? WidgetPrefs.pingHost : ""
    property var pings: []
    property bool pingError: false
    onPingTargetChanged: {
        pings = []
        pingError = false
        if (ping.running) ping.running = false
        if (pingTarget) pingClock.restart()
    }
    readonly property Timer pingClock: Timer {
        running: !!feeds.pingTarget
        interval: WidgetPrefs.savingPower ? 30000 : 5000
        repeat: true
        triggeredOnStart: true
        onTriggered: {
            if (!feeds.pingTarget || feeds.ping.running) return
            feeds.ping.host = feeds.pingTarget
            feeds.ping.ms = -1
            feeds.ping.exec(["ping", "-n", "-c", "1", "-W", "2", "-w", "3", feeds.pingTarget])
        }
    }
    readonly property Process ping: Process {
        property string host
        property real ms: -1
        environment: ({LC_ALL:"C"})
        stdout: SplitParser {
            onRead: line => {
                const match = line.match(/time[=<]([\d.]+)\s*ms/)
                if (match) feeds.ping.ms = Number(match[1])
            }
        }
        onExited: code => {
            if (!host || host !== feeds.pingTarget) return
            feeds.pingError = (code !== 0 && code !== 1) || (code === 0 && !(ms >= 0))
            if (!feeds.pingError) feeds.pings = feeds.pings.slice(-29).concat([code === 0 ? ms : -1])
        }
    }
    property var levels: []
    readonly property bool musicEnabled: !WidgetPrefs.savingPower && WidgetPrefs.enabled("music")
    readonly property bool animatedSpectrum: !WidgetPrefs.savingPower && WidgetPrefs.enabled("artSpectrum")
    readonly property string spectrum: musicEnabled ? levels.map(v => " ▂▃▄▅▆▇██"[v] || " ").join("") : ""
    // Some games and browsers do not publish MPRIS playback. Track output
    // links only while the ASCII wave needs them. Exclude capture streams
    // so that CAVA cannot keep itself alive through its monitor input.
    readonly property bool wallpaperAudio: WidgetPrefs.asciiMusic && Quickshell.screens.some(s => WidgetPrefs.wallpaperVisible(s.name))
    readonly property bool waveEnabled: animatedSpectrum || wallpaperAudio || (!WidgetPrefs.sessionLocked && WidgetPrefs.edgeWave
        && WidgetPrefs.uncoveredScreens.length > 0)
    readonly property var playbackLinks: waveEnabled && !Sys.media.playing
        ? Pipewire.links.values.filter(link => link.source?.type === PwNodeType.AudioOutStream) : []
    readonly property PwObjectTracker playbackTracker: PwObjectTracker { objects: feeds.playbackLinks }
    readonly property bool wavePlaying: waveEnabled && (Sys.media.playing
        || playbackLinks.some(link => link.state === PwLinkState.Active))
    readonly property bool needsAudio: wavePlaying || (musicEnabled && Sys.media.playing)
    onNeedsAudioChanged: if (!needsAudio) audioRetry.stop()
    readonly property Timer audioRetry: Timer {
        interval: 5000
        onTriggered: if (feeds.needsAudio && !feeds.analyzer.running) feeds.analyzer.exec(feeds.analyzer.command)
    }
    readonly property Process analyzer: Process {
        command: ["cava", "-p", Quickshell.shellPath("widget-spectrum.conf")]
        running: feeds.needsAudio
        onExited: {
            feeds.levels = []
            lastLine = ""
            if (feeds.needsAudio) feeds.audioRetry.restart()
        }
        property string lastLine: ""
        stdout: SplitParser {
            onRead: line => {
                if (!feeds.needsAudio) return
                // The animated waveform also uses phase. Only a silent
                // waveform or a static spectrum can skip identical frames.
                if (line === feeds.analyzer.lastLine && (!feeds.animatedSpectrum || !feeds.levels.some(v => v))) return
                const values = line.trim().split(";").filter(s => s.length)
                if (values.length !== 20) return
                feeds.analyzer.lastLine = line
                feeds.levels = values.map(v => Math.max(0, Math.min(8, Number(v) || 0)))
            }
        }
    }
    // One request for the entire session, independent of the number of outputs.
    property var weather: null
    readonly property string weatherKey: WidgetPrefs.enabled("artWeather") && WidgetPrefs.weatherCity
        ? WidgetPrefs.language + "/" + WidgetPrefs.weatherCity : ""
    property string savedWeatherKey: ""
    property double lastForecast: 0
    onWeatherKeyChanged: {
        if (weatherKey && weatherKey !== savedWeatherKey) weather = null
        weatherInterval.stop()
        weatherDelay.stop()
        if (weatherQuery.running) weatherQuery.running = false
        if (weatherKey) {
            const period = (WidgetPrefs.savingPower ? 60 : 20) * 60000
            const age = Date.now() - lastForecast
            if (weather && savedWeatherKey === weatherKey && age >= 0 && age < period) {
                weatherInterval.interval = period - age
                weatherInterval.restart()
            } else weatherDelay.restart()
        }
    }
    readonly property Timer weatherDelay: Timer {
        interval: 350
        onTriggered: {
            if (!feeds.weatherKey) return
            if (feeds.weatherQuery.running) { restart(); return }
            feeds.weatherQuery.key = feeds.weatherKey
            feeds.weatherQuery.exec(["python3", Quickshell.shellPath("scripts/ascii-weather.py"),
                                     WidgetPrefs.weatherCity, WidgetPrefs.language])
        }
    }
    readonly property Timer weatherInterval: Timer {
        interval: (WidgetPrefs.savingPower ? 60 : 20) * 60000
        onTriggered: feeds.weatherDelay.restart()
    }
    readonly property Process weatherQuery: Process {
        property string key: ""
        stdout: StdioCollector {
            onStreamFinished: {
                if (feeds.weatherQuery.key !== feeds.weatherKey) return
                try { feeds.weather = JSON.parse(text) }
                catch (error) { feeds.weather = {error:"network"} }
            }
        }
        onExited: code => {
            if (!feeds.weatherKey || key !== feeds.weatherKey) return
            if (code !== 0) feeds.weather = {error:"network"}
            feeds.savedWeatherKey = key
            feeds.lastForecast = Date.now()
            feeds.weatherInterval.interval = (WidgetPrefs.savingPower ? 60 : 20) * 60000
            feeds.weatherInterval.restart()
        }
    }
    property var events: []
    property var observed: null
    readonly property var devices: WidgetPrefs.enabled("events") ? Quickshell.screens.map(s => s.name)
        .concat(Bt.devices.filter(d=>d.connected).map(d=>"BT " + Bt.displayName(d))) : []
    onDevicesChanged: {
        const next = devices
        if (observed && WidgetPrefs.enabled("events")) {
            for (const name of next.filter(x=>!observed.includes(x))) record("+ " + name)
            for (const name of observed.filter(x=>!next.includes(x))) record("− " + name)
        }
        observed = WidgetPrefs.enabled("events") ? next : null
    }
    function record(label) {
        events = [[Date.now(),label]].concat(events.slice(0,2))
    }
    readonly property Connections media: Connections {
        target: Sys.media
        enabled: WidgetPrefs.enabled("events")
        function onTitleChanged() { if (Sys.media.title) feeds.record("♫ " + Sys.media.title) }
    }
}
