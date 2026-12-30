import QtQuick
import Quickshell
import Quickshell.Io

// Громкость через wpctl (scripts/volume.sh).
QtObject {
    id: root

    property int pct: -1
    property bool muted: false

    readonly property Process worker: Process {
        command: ["bash", Quickshell.shellPath("scripts/volume.sh")]
        running: true
        stdout: SplitParser {
            onRead: line => {
                const p = line.trim().split(/\s+/)
                if (p.length < 3 || p[0] !== "vol")
                    return
                root.pct = Number(p[1])
                root.muted = p[2] === "1"
            }
        }
    }
}
