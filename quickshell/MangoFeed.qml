import QtQuick
import Quickshell
import Quickshell.Io
import "WindowOps.js" as Ops

QtObject {
    id: feed
    required property bool requested
    readonly property bool mango: !!Quickshell.env("MANGO_INSTANCE_SIGNATURE")
    readonly property bool active: requested && mango
    property var clients: []
    property bool ready: false
    property bool failed: false
    readonly property var focused: clients.find(c => c.focused && c.visible) || null
    onActiveChanged: {
        clients = []
        ready = false
        failed = false
        if (!active) retry.stop()
    }
    readonly property Process stream: Process {
        command: ["mmsg","watch","all-clients"]
        running: feed.active
        stdout: SplitParser {
            onRead: line => {
                if (!feed.active) return
                try {
                    feed.clients = Ops.clients(JSON.parse(line))
                    feed.ready = true
                    feed.failed = false
                } catch (e) { feed.failed = true }
            }
        }
        onExited: {
            feed.clients = []
            feed.ready = false
            if (feed.active) {
                feed.failed = true
                feed.retry.restart()
            }
        }
    }
    readonly property Timer retry: Timer {
        interval: 3500
        onTriggered: if (feed.active && !feed.stream.running) feed.stream.exec(feed.stream.command)
    }
}
