pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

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
