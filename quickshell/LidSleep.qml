pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Io

// One listener for the session, independent of the bar and monitor count.
// Leave logind and swayidle in charge of native sleep. If logind ignores a
// docked lid, request suspend ourselves only after a confirmed session lock.
Scope {
    id: lid
    readonly property bool enabled: WidgetPrefs.sleepOnLid
    readonly property var saverCommand: ["timeout","1","qs","-p",Quickshell.shellPath("kiroshi-lock/shell.qml"),
                                         "ipc","call","sessionLock","showSaver"]
    property bool closed: false
    property bool sleeping: false
    property bool resumeSaver: false
    property bool pending: false
    property double closedAt: 0
    property int cycle: 0
    function cancel() {
        pending = false
        delay.stop()
    }
    function reset() {
        cancel()
        closed = false
        sleeping = false
        resumeSaver = false
        cycle++
    }
    onEnabledChanged: if (!enabled) reset()
    function fresh() {
        const age = Date.now() - closedAt
        return enabled && closed && pending && !sleeping && age >= 0 && age < 8000
    }
    function accept(line) {
        if (!enabled) return
        const prepare = line.match(/^\/org\/freedesktop\/login1: org\.freedesktop\.login1\.Manager\.PrepareForSleep \((true|false),\)$/)
        if (prepare) {
            cancel()
            sleeping = prepare[1] === "true"
            if (!sleeping && resumeSaver) {
                resumeSaver = false
                Quickshell.execDetached(saverCommand)
            }
            return
        }
        if (!line.startsWith("/org/freedesktop/login1: org.freedesktop.DBus.Properties.PropertiesChanged ('org.freedesktop.login1.Manager',")) return
        const change = line.match(/'LidClosed':\s*<(true|false)>/)
        if (!change || closed === (change[1] === "true")) return
        closed = change[1] === "true"
        if (!closed) {
            cancel()
            if (!sleeping) resumeSaver = false
            return
        }
        cycle++
        closedAt = Date.now()
        resumeSaver = true
        pending = !sleeping
        Ui.closeAll()
        // The power menu, swayidle and this listener share the launcher's
        // flock. A concurrent before-sleep hook cannot create a second lock.
        if (!locker.running) locker.running = true
    }
    Process {
        id: events
        command: ["gdbus","monitor","--system","--dest","org.freedesktop.login1",
                  "--object-path","/org/freedesktop/login1"]
        environment: ({LC_ALL:"C"})
        running: lid.enabled
        stdout: SplitParser { onRead: line => lid.accept(line) }
        onExited: {
            lid.reset()
            if (lid.enabled) retry.restart()
        }
    }
    Timer {
        id: retry
        interval: 10000
        onTriggered: if (lid.enabled && !events.running) events.exec(events.command)
    }
    Process {
        id: locker
        command: [Quickshell.shellPath("kiroshi-lock/lock")]
        onExited: code => {
            if (!lid.enabled || code !== 0) return
            if (lid.fresh()) delay.restart()
            else if (lid.closed && lid.resumeSaver) Quickshell.execDetached(lid.saverCommand)
        }
    }
    Timer {
        running: lid.pending
        interval: 8000
        onTriggered: {
            lid.cancel()
            Quickshell.execDetached(["notify-send","-a","Revelation Shell","--",
                WidgetPrefs.label("Блокировка не подтверждена. Revelation не отправил запрос сна.",
                                  "Lock confirmation failed. Revelation did not request suspend.")])
        }
    }
    Timer {
        id: delay
        // Allow native PrepareForSleep to arrive, or a quick reopen to
        // cancel. A late reply after resume must never put the laptop back to sleep.
        interval: 600
        onTriggered: if (lid.fresh() && !confirm.running) {
            confirm.cycle = lid.cycle
            confirm.running = true
        }
    }
    Process {
        id: confirm
        property int cycle: 0
        command: lid.saverCommand
        stdout: StdioCollector {
            onStreamFinished: {
                if (text.trim() !== "true" || confirm.cycle !== lid.cycle || !lid.fresh()) return
                lid.cancel()
                if (!suspend.running) suspend.running = true
            }
        }
    }
    Process {
        id: suspend
        command: ["systemctl","--no-ask-password","suspend"]
        onExited: code => {
            if (code !== 0) Quickshell.execDetached(["notify-send","-a","Revelation Shell","--",
                WidgetPrefs.label("Система отклонила переход в сон. Экран заблокирован.",
                                  "Suspend was declined. The screen was locked.")])
        }
    }
}
