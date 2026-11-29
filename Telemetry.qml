import QtQuick
import Quickshell
import Quickshell.Io

// Живые метрики: CPU / MEM / батарея.
// Всю тяжёлую работу делает scripts/telemetry.sh —
// скрипт печатает строки "telemetry <cpu> <mem> <bat> <charging>".
QtObject {
    id: root

    property int cpu: 0
    property int mem: 0
    property int bat: -1        // -1 = батареи нет
    property bool charging: false
    property int uptime: 0      // секунды

    readonly property Process worker: Process {
        command: ["bash", Quickshell.shellPath("scripts/telemetry.sh"), String(Theme.telemetryInterval)]
        running: true
        stdout: SplitParser {
            onRead: line => {
                const parts = line.trim().split(/\s+/)
                if (parts.length < 6 || parts[0] !== "telemetry")
                    return
                root.cpu = Number(parts[1]) || 0
                root.mem = Number(parts[2]) || 0
                root.bat = Number(parts[3])
                root.charging = parts[4] === "1"
                root.uptime = Number(parts[5]) || 0
            }
        }
    }
}
