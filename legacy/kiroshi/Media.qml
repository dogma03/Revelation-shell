import QtQuick
import Quickshell
import Quickshell.Io

// Что играет сейчас — данные от playerctl (scripts/media.sh).
QtObject {
    id: root

    property string status: "none"
    property string artist: ""
    property string title: ""

    readonly property bool active: status !== "none" && status !== ""
    readonly property bool playing: status === "Playing"

    readonly property Process worker: Process {
        command: ["bash", Quickshell.shellPath("scripts/media.sh")]
        running: true
        stdout: SplitParser {
            onRead: line => {
                if (!line.startsWith("media "))
                    return
                const body = line.substring(6)
                if (body.trim() === "none") {
                    root.status = "none"
                    root.artist = ""
                    root.title = ""
                    return
                }
                const p = body.split("|")
                root.status = p[0] || ""
                root.artist = p[1] || ""
                root.title = p.slice(2).join("|") || ""
            }
        }
    }
}
