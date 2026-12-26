import QtQuick
import Quickshell
import Quickshell.Io

ShellRoot {
    id: suite
    property int step: 0
    property var first: QuickTimers
    property var stream: CaptureFeed
    TypingTools { id: typing; blocked: false }
    function check(value, message) {
        if (!value) throw new Error(message)
    }
    function run() {
        switch (step++) {
        case 0: {
            check(WidgetPrefs.settingsLoaded && WidgetPrefs.rememberLayout,"initial settings")
            check(CaptureFeed.active && CaptureFeed.monitor.running,"monitor starts on initial load")
            check(QuickTimers.entries.length === 1 && QuickTimers.entries[0].label === "restore","recover timer")
            QuickTimers.add({ms:60000,label:"чай"})
            check(QuickTimers.entries.length === 2 && QuickTimers.entries[0].label === "чай","nearest timer first")
            check(QuickTimers.suggestions("таймер 15м чай")[0].timer.ms === 900000,"launcher input")
            QuickTimers.remove(QuickTimers.suggestions("таймер ")[0].cancelTimer)
            check(QuickTimers.entries.length === 1 && QuickTimers.entries[0].label === "restore","cancel one")
            QuickTimers.update([])
            check(QuickTimers.remaining === "" && !QuickTimers.clock.running,"stop empty clock")
            typing.current = "editor"
            typing.restore()
            check(typing.choices.get("editor") === "US","first app")
            break
        }
        case 1: {
            check(CaptureFeed.badge === "МИК","microphone badge")
            check(CaptureFeed.streams.length === 1 && CaptureFeed.streams[0].app === "Recorder","stream attribution")
            Sys.telemetry.directCameras = ["Direct"]
            KbLayout.activeCode = "RU"
            check(typing.choices.get("editor") === "RU","manual switch")
            typing.current = "terminal"
            break
        }
        case 2: {
            check(CaptureFeed.streams.length === 2,"direct camera")
            CaptureFeed.accept('[{"id":4,"info":null}]')
            KbLayout.activeCode = "US"
            check(typing.choices.get("terminal") === "US","second app")
            typing.current = "editor"
            break
        }
        case 3: {
            check(CaptureFeed.badge === "КАМ","stream removed")
            check(KbLayout.activeCode === "RU" && KbLayout.switches === 1,"restore editor once")
            typing.current = "terminal"
            break
        }
        case 4: {
            check(KbLayout.activeCode === "US" && KbLayout.switches === 2,"restore terminal once")
            Sys.telemetry.history.locked = true
            check(!CaptureFeed.active && !CaptureFeed.streams.length,"stop device monitor at lock")
            WidgetPrefs.saveValues({rememberLayout:false,privacyIndicator:false,presenting:true})
            Sys.telemetry.history.locked = false
            check(typing.choices.size === 0,"disable layout memory")
            check(!CaptureFeed.active && !CaptureFeed.streams.length,"discard captures on disable")
            QuickTimers.update([{due:Date.now()-1,label:"secret"}])
            check(QuickTimers.suggestions("таймер ")[0].name !== "secret","hide private name")
            QuickTimers.tick()
            check(!QuickTimers.entries.length,"timer expired")
            break
        }
        default:
            console.log("Revelation session checks passed")
            Qt.quit()
        }
    }
    Timer { interval: 185; repeat: true; running:true; onTriggered: suite.run() }
}
