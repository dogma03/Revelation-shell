import QtQuick
import Quickshell

ShellRoot {
    id: suite
    readonly property var journal: Sys.telemetry.history
    property var writes: []
    readonly property string boot: "00000000-0000-0000-0000-000000000001"
    readonly property string nextBoot: "00000000-0000-0000-0000-000000000002"
    Connections {
        target: suite.journal
        function onCommand(line) { suite.writes.push(line) }
    }
    FloatingWindow {
        implicitWidth: 460
        implicitHeight: 180
        Row {
            MonitorCard { id: first; kind: "lifetime" }
            MonitorCard { id: second; kind: "lifetime" }
        }
    }
    function check(value, name) { if (!value) throw new Error(name) }
    function read(id, seconds, record) {
        journal.receive("lifetime "+JSON.stringify({boot:id,seconds,installed:"2025-10-07",record}))
    }
    function last() { return JSON.parse(writes[writes.length-1].slice("lifetime ".length)) }
    Timer {
        running: true; interval: 270
        onTriggered: {
            try {
                check(WidgetPrefs.enabled("lifetime"), "visible")
                journal.connected = true
                check(writes.length === 1 && writes[0] === "lifetime read","one reader")
                read(boot,3600,null)
                check(first.item.age > 0 && first.item.minutes === 60 && first.item.total === 0,"first show")
                check(first.item.stats.boots === 1 && last()[0] === boot, "boot id")
                Sys.telemetry.uptime = 3888
                journal.sample(Date.now(),61,5.4)
                check(writes.length === 2 && second.item.total === 288, "single shared counter")
                Sys.telemetry.uptime = 3910
                journal.sample(Date.now(),61,5.4)
                check(writes.length === 3 && last()[3] === 310, "checkpoint")
                const saved = last()
                journal.connected = false
                journal.connected = true
                Sys.telemetry.uptime = 3920
                read(boot,3920,saved)
                check(first.item.stats.boots === 1 && first.item.total === 320, "restart same boot")
                journal.connected = false
                journal.connected = true
                Sys.telemetry.uptime = 121
                read(nextBoot,121,saved)
                check(first.item.stats.boots === 2 && first.item.total === 431 && last()[3] === 431, "reboot")
                const count = writes.length
                for (const settings of [{asciiEnabled:false},{asciiEnabled:true,minimalBar:true},
                        {minimalBar:false,powerMode:"maximum"}]) {
                    WidgetPrefs.saveValues(settings)
                    journal.saveLifetime(1000)
                    check(!journal.lifetimeVisible && writes.length === count, "suspended")
                }
                WidgetPrefs.saveValues({powerMode:"balanced",language:"en"})
                check(journal.lifetimeVisible && first.item.duration(61) === "1 h 01 min", "English")
                WidgetPrefs.publishShare("sharing")
                check(!journal.lifetimeVisible, "privacy")
                WidgetPrefs.publishShare("idle")
                WidgetPrefs.sessionLocked = true
                check(!journal.lifetimeVisible, "lock")
                WidgetPrefs.sessionLocked = false
                check(journal.lifetimeVisible && first.item.stats.boots === 2,"resume")
                WidgetPrefs.coveredOutputs = Quickshell.screens.map(screen => screen.name)
                check(!journal.lifetimeVisible && journal.lifetimeTracking, "tracking under windows")
                journal.saveLifetime(800)
                check(last()[3] === 1110, "save before reboot under windows")
                WidgetPrefs.save("lifetime",0)
                check(!journal.lifetimeTracking, "stop when removed from layout")
                WidgetPrefs.save("lifetime",1)
                WidgetPrefs.coveredOutputs = []
                check(journal.clear("lifetime"),"reset")
                read(boot,9999,saved)
                check(!journal.lifetime,"ignore stale message")
                journal.receive("cleared lifetime ok")
                check(writes[writes.length-1] === "lifetime read","reread after reset")
                read(nextBoot,121,null)
                check(first.item.total === 0 && first.item.stats.boots === 1, "reset counters")
                journal.connected = false
                journal.connected = true
                read(nextBoot,121,["bad"])
                check(journal.lifetimeError && !journal.lifetime, "broken journal")
                console.log("Lifetime passed")
            } finally { Qt.quit() }
        }
    }
}
