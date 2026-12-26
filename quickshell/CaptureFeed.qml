pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import "CaptureModel.js" as Model

QtObject {
    id: feed
    readonly property bool active: WidgetPrefs.privacyIndicator && WidgetPrefs.moduleAssigned("privacy")
        && !Sys.telemetry.history.locked
    property bool unavailable: false
    property var graph: new Map()
    property var streams: []
    property var frame: []
    property int frameSize: 0
    readonly property var devices: active ? Sys.telemetry.directCameras : []
    onDevicesChanged: if (active) refresh.restart()
    readonly property string badge: {
        const kinds = new Set(streams.map(r => r.kind))
        const names = {mic:WidgetPrefs.label("МИК","MIC"),camera:WidgetPrefs.label("КАМ","CAM"),
            screen:WidgetPrefs.label("ЭКР","SCR"),video:WidgetPrefs.label("ВИД","VID")}
        return Array.from(kinds).map(k => names[k]).concat(unavailable ? ["?"] : []).join("·")
    }
    function reset() {
        frame = []
        frameSize = 0
        graph.clear()
        streams = []
        refresh.stop()
    }
    onActiveChanged: {
        reset()
        retry.stop()
        unavailable = false
        if (active) monitor.running = true
        else monitor.running = false
    }
    function accept(line) {
        if (!active || (!frame.length && !line.startsWith("["))) return
        frame.push(line)
        frameSize += line.length
        if (frameSize > 16777216) {
            unavailable = true
            monitor.running = false
            return
        }
        if (!line.startsWith("]") && !(line.startsWith("[") && line.trim().endsWith("]"))) return
        try {
            Model.merge(graph,JSON.parse(frame.join("\n")))
            unavailable = false
            refresh.restart()
        } catch(e) { unavailable = true }
        frame = []
        frameSize = 0
    }
    readonly property Timer refresh: Timer {
        interval: 50
        onTriggered: feed.streams = Model.list(feed.graph,feed.devices)
    }
    readonly property Timer retry: Timer {
        interval: 15000
        onTriggered: if (feed.active) feed.monitor.running = true
    }
    readonly property Process monitor: Process {
        command: ["pw-dump","-N","-m"]
        stdout: SplitParser { onRead: line => feed.accept(line) }
        onExited: {
            feed.reset()
            if (feed.active) {
                feed.unavailable = true
                feed.refresh.restart()
                feed.retry.restart()
            }
        }
    }
}
