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
    readonly property bool sampling: WidgetPrefs.enabled("disk") || WidgetPrefs.enabled("heat") || WidgetPrefs.enabled("radar")
    onSamplingChanged: if (!sampling) {
        sample = {}
        disks = []
        traffic = []
    }
    function receive(data) {
        sample = data
        if (data.disk) disks = disks.slice(-23).concat([data.disk])
        if (data.net) traffic = traffic.slice(-5).concat([data.net])
    }
    readonly property var captureLinks: WidgetPrefs.conditional("mic") && WidgetPrefs.moduleAssigned("mic")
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
    readonly property Timer updateTimer: Timer {
        interval: WidgetPrefs.savingPower ? 7200000 : 3600000
        repeat: true
        triggeredOnStart: true
        running: WidgetPrefs.enabled("updates") || (WidgetPrefs.moduleAssigned("updates")
            && (!WidgetPrefs.minimalBar || WidgetPrefs.conditional("updates")))
        onTriggered: if (!feeds.updateCheck.running) {
            feeds.updateError = ""
            feeds.updateCheck.running = true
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
    property string spectrum: ""
    readonly property bool needsAudio: !WidgetPrefs.savingPower && WidgetPrefs.enabled("music") && Sys.media.playing
    readonly property Timer audioRetry: Timer {
        interval: 5000
        onTriggered: if (feeds.needsAudio && !feeds.analyzer.running) feeds.analyzer.exec(feeds.analyzer.command)
    }
    readonly property Process analyzer: Process {
        command: ["cava", "-p", Quickshell.shellPath("widget-spectrum.conf")]
        running: feeds.needsAudio
        onExited: {
            feeds.spectrum = ""
            if (feeds.needsAudio) feeds.audioRetry.restart()
        }
        stdout: SplitParser {
            onRead: line => {
                const values = line.trim().split(";").filter(s => s.length)
                if (values.length === 20) {
                    const levels = values.map(v => Math.max(0, Math.min(8, Number(v) || 0)))
                    feeds.spectrum = levels.map(v => " ▂▃▄▅▆▇██"[v] || " ").join("")
                }
            }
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
