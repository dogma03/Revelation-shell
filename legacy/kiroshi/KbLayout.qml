pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

// Раскладка физической клавиатуры + Caps Lock.
// hyprctl devices -j опрашивается раз в секунду: это дешевле и надёжнее,
// чем разбирать все события socket2.
QtObject {
    id: root

    property string device: ""
    property var layouts: []
    property int index: 0
    property bool caps: false

    readonly property string activeCode: layouts.length > 0 && index >= 0 && index < layouts.length
        ? layouts[index].toUpperCase()
        : ""

    function apply(devs) {
        const exclude = /(virtual|gsr|power|sleep|gpio|wmi|consumer-control|system-control|audio|mouse|dongle|button)/i

        let cands = devs.filter(k => (k.layout || "").indexOf(",") >= 0
                                  && !exclude.test(k.name || ""))
        if (cands.length === 0)
            cands = devs.filter(k => (k.layout || "") !== ""
                                  && !exclude.test(k.name || ""))

        let k = null
        if (device !== "")
            k = cands.find(x => x.name === device) || null
        if (!k)
            k = cands.find(x => x.main) || cands[0] || null

        if (!k) {
            device = ""
            layouts = []
            index = 0
            caps = false
            return
        }

        device = k.name
        const l = (k.layout || "").split(",").map(s => s.trim()).filter(s => s !== "")
        layouts = l
        index = (k.active_layout_index >= 0 && k.active_layout_index < l.length)
            ? k.active_layout_index
            : 0
        caps = !!k.capsLock
    }

    function pollNow() {
        if (!poll.running)
            poll.running = true
    }

    function next() {
        if (device === "")
            return
        runner.command = ["hyprctl", "switchxkblayout", device, "next"]
        runner.running = true
        refreshSoon.restart()
    }

    readonly property Process poll: Process {
        command: ["hyprctl", "devices", "-j"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const data = JSON.parse(text)
                    root.apply(data.keyboards || [])
                } catch (e) {
                    // hyprctl может вернуть пустоту во время перезагрузки
                }
            }
        }
    }

    readonly property Process runner: Process {}


    readonly property Timer timer: Timer {
        interval: 1000
        repeat: true
        running: true
        triggeredOnStart: true
        onTriggered: root.pollNow()
    }

    readonly property Timer refreshSoon: Timer {
        interval: 150
        onTriggered: root.pollNow()
    }
}
