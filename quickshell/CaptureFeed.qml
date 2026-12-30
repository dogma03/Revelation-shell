pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import "CaptureModel.js" as Model

QtObject {
    id: feed
    readonly property bool active: WidgetPrefs.privacyIndicator && WidgetPrefs.moduleAssigned("privacy")
        && !Sys.telemetry.history.locked
    readonly property bool autoHide: WidgetPrefs.autoPresentation
    readonly property bool watching: active || autoHide
    property bool unavailable: false
    property var graph: new Map()
    property var streams: []
    // Mutate a local buffer instead of notifying QML for every line of a dump.
    readonly property var frame: ({lines: [], size: 0})
    readonly property var devices: active ? Sys.telemetry.directCameras : []
    onDevicesChanged: if (active) schedule()
    readonly property string badge: {
        const kinds = new Set(streams.map(r => r.kind))
        const names = {mic:WidgetPrefs.label("МИК","MIC"),camera:WidgetPrefs.label("КАМ","CAM"),
            screen:WidgetPrefs.label("ЭКР","SCR"),video:WidgetPrefs.label("ВИД","VID")}
        return Array.from(kinds).map(k => names[k]).concat(unavailable ? ["?"] : []).join("·")
    }
    function reset() {
        frame.lines = []
        frame.size = 0
        graph.clear()
        streams = []
        refresh.stop()
    }
    function schedule() {
        // Coalesce a burst within the current event loop. Do not wait for a
        // timer to hide private data. Brief link changes during a share can
        // still settle before we show anything again.
        if (autoHide && !WidgetPrefs.presenting) Qt.callLater(feed.publish)
        else if (!refresh.running) refresh.start()
    }
    function publish() {
        const rows = watching ? Model.list(graph, devices, !active) : []
        if (active && (streams.length !== rows.length || rows.some((row, i) =>
                row.kind !== streams[i].kind || row.app !== streams[i].app || row.sharing !== streams[i].sharing)))
            streams = rows
        WidgetPrefs.publishShare(!autoHide ? "idle" : rows.some(row => row.sharing)
            ? "sharing" : unavailable ? "unavailable" : "idle")
    }
    onActiveChanged: {
        if (!active) streams = []
        else schedule()
    }
    onAutoHideChanged: if (!autoHide || active) publish()
    onWatchingChanged: {
        reset()
        retry.stop()
        unavailable = false
        if (!watching) publish()
        monitor.running = watching
    }
    function accept(line) {
        if (!watching || (!frame.lines.length && !line.startsWith("["))) return
        frame.lines.push(line)
        frame.size += line.length
        if (frame.size > 16777216) {
            unavailable = true
            monitor.running = false
            return
        }
        if (!line.startsWith("]") && !(line.startsWith("[") && line.trim().endsWith("]"))) return
        let publishNeeded = unavailable || !WidgetPrefs.shareOwner
        try {
            const changed = Model.merge(graph, JSON.parse(frame.lines.length === 1 ? line : frame.lines.join("\n")))
            publishNeeded = publishNeeded || changed
            unavailable = false
        } catch(e) { unavailable = true; publishNeeded = true }
        if (publishNeeded) schedule()
        frame.lines = []
        frame.size = 0
    }
    readonly property Timer refresh: Timer {
        interval: 32
        onTriggered: feed.publish()
    }
    readonly property Timer retry: Timer {
        interval: 5000
        onTriggered: if (feed.watching) feed.monitor.running = true
    }
    readonly property Process monitor: Process {
        command: ["pw-dump","-N","-m"]
        stdout: SplitParser { onRead: line => feed.accept(line) }
        onExited: {
            feed.reset()
            if (feed.watching) {
                feed.unavailable = true
                feed.publish()
                feed.retry.restart()
            }
        }
    }
}
