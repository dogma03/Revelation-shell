// The private profile supplies two named output fixtures and a fake worker.
import QtQuick

Timer {
    required property var hub
    readonly property var lamp: hub.testLamp
    property int step: 0
    interval: 180
    repeat: true
    running: true
    function check(value, label) { if (!value) throw new Error(label) }
    function state() { return JSON.parse(hub.testApi.keyboardLight("status")) }
    function paused(reason) {
        check(!lamp.job.running && !lamp.reply && state().state === reason, "expected pause " + reason)
    }
    function synced(output) {
        const reply = state()
        check(lamp.job.running && reply.state === "sync" && reply.output === output
              && reply.color === "#7952db", "expected sync on "+output+" "+JSON.stringify(reply))
    }
    onTriggered: {
        switch (step++) {
        case 0:
            paused("off")
            check(!lamp.followFocus, "no window tracking for lighting by default")
            WidgetPrefs.save("keyboardLight", true)
            break
        case 1:
            synced("eDP-1")
            check(lamp.followFocus && hub.testFeed.requested, "reuse the MangoWM feed")
            hub.testFeed.clients = [{visible:true,focused:true,output:"DP-1"}]
            break
        case 2:
            synced("DP-1")
            WidgetPrefs.saveValues({lightOutput:"eDP-1", lightStyle:"average", lightBrightness:55,
                                    lightTempo:"soft", lightServer:false, lightBrighten:false})
            break
        case 3:
            synced("eDP-1")
            check(!lamp.followFocus, "fixed display")
            WidgetPrefs.saveValues({powerMode:"eco", lightAllKeyboards:true})
            break
        case 4:
            synced("eDP-1")
            check(JSON.parse(lamp.submitted).eco, "eco")
            check(JSON.parse(lamp.submitted).allKeyboards === true, "all keyboards")
            WidgetPrefs.save("lightOutput", "unplugged")
            break
        case 5:
            paused("display")
            WidgetPrefs.save("lightOutput", "DP-1")
            break
        case 6:
            synced("DP-1")
            WidgetPrefs.publishShare("sharing")
            break
        case 7:
            paused("private")
            WidgetPrefs.publishShare("idle")
            break
        case 8:
            synced("DP-1")
            Sys.telemetry.history.locked = true
            break
        case 9:
            paused("private")
            Sys.telemetry.history.locked = false
            break
        case 10:
            synced("DP-1")
            check(JSON.parse(lamp.submitted).allKeyboards === true, "restore all keyboards after unlock")
            WidgetPrefs.saveValues({powerMode:"ultra", lightAllKeyboards:false})
            break
        case 11:
            paused("power")
            WidgetPrefs.save("powerMode", "balanced")
            break
        case 12:
            synced("DP-1")
            hub.testApi.keyboardLight("retry")
            WidgetPrefs.save("keyboardLight", false)
            WidgetPrefs.save("keyboardLight", true)
            break
        case 13:
            synced("DP-1")
            WidgetPrefs.save("keyboardLight", false)
            break
        case 14:
            paused("off")
            console.log("Keyboard sync lifecycle passed")
            Qt.quit()
        }
    }
}
