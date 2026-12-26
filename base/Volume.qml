import QtQuick
import Quickshell
import Quickshell.Io

// Снимок аудиоустройств обновляется по событиям сервера.
QtObject {
    id: root

    property int pct: -1
    property bool muted: false

    property var microphone: null
    property var outputs: []
    property bool failed: false
    property var pending: []
    readonly property string executable: Quickshell.shellPath("kiroshi-audio")

    function act(args) {
        pending.push(args)
        runNext()
    }
    function runNext() {
        if (action.running || !pending.length)
            return
        failed = false
        action.exec([executable].concat(pending.shift()))
    }
    readonly property Process action: Process {
        onExited: code => {
            root.failed = code !== 0
            if (root.failed)
                console.warn("Revelation: не удалось изменить настройки звука")
            Qt.callLater(root.runNext)
        }
    }
    readonly property Process worker: Process {
        command: [root.executable]
        running: true
        stdout: SplitParser {
            onRead: line => {
                const state = JSON.parse(line)
                root.pct = state.pct
                root.muted = state.muted
                root.microphone = state.mic
                root.outputs = state.outputs
            }
        }
    }
}
