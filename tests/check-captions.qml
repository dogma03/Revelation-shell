import QtQuick
import Quickshell

ShellRoot {
    FloatingWindow { visible: true; implicitWidth: 80; implicitHeight: 80 }
    Timer {
        id: test
        property int step: 0
        property int ticks: 0
        property string key: "44-0123456789abcdef"
        property string start: "start:" + key + ":en:ru"
        interval: 80
        running: true
        repeat: true
        function verify(value, message) { if (!value) throw new Error(message) }
        function call(action) { return JSON.parse(Captions.request(action)) }
        function run() {
            if (++ticks > 100) throw new Error("stuck at "+step+" / "+Captions.state)
            const overlay = Captions.overlay.item
            switch (step) {
            case 0:
                if (!WidgetPrefs.settingsLoaded) return
                verify(!Captions.active && !Captions.job.running && !overlay, "idle")
                verify(call("start:1:bad:de").state === "invalid" && !Captions.job.running, "invalid parameters")
                call("stop")
                call("preview")
                break
            case 1:
                if (!overlay?.visible) return
                verify(!overlay.focusable && !!overlay.mask && overlay.anchors.bottom, "passive bottom overlay")
                verify(overlay.clearance > 90 && overlay.clearance < 120 && overlay.implicitWidth <= 1101, "HUD clearance")
                verify(!Captions.job.running && Captions.line.includes("игры"), "preview without recording")
                verify(Captions.needsFocus, "automatic display")
                WidgetPrefs.saveValues({captionPosition:"top",captionSize:34,captionOutput:"game"})
                break
            case 2:
                if (!overlay?.anchors.top) return
                verify(!overlay.anchors.bottom && overlay.implicitHeight >= 50, "resize and move")
                verify(overlay.display.name === "game" && !Captions.needsFocus, "pin to second display")
                Captions.focusedOutput = "bench"
                WidgetPrefs.save("captionOutput","unplugged")
                verify(call(start).active, "start")
                break
            case 3:
                if (!Captions.line.startsWith("<b>")) return
                verify(overlay.display.name === "bench" && Captions.needsFocus, "fallback to focused screen")
                verify(overlay?.visible && overlay.implicitHeight > 75 && overlay.implicitWidth <= 1101, "long caption wraps")
                verify(!Captions.request("status").includes("<b>") && call("status").state === "listening", "no transcript in state")
                verify(call("stop").active === false && !Captions.line, "immediate clear")
                break
            case 4:
                if (Captions.job.running) return
                verify(!Captions.line && Captions.lastKey === key && !overlay, "no late result")
                Captions.toggle()
                break
            case 5:
                if (Captions.state !== "listening") return
                WidgetPrefs.sessionLocked = true
                verify(call(start).state === "private" && !Captions.line && !Captions.lastKey, "lock")
                break
            case 6:
                if (Captions.job.running) return
                WidgetPrefs.sessionLocked = false
                verify(!call("status").active, "no auto resume")
                call(start)
                break
            case 7:
                if (!Captions.line.startsWith("<b>")) return
                WidgetPrefs.publishShare("sharing")
                verify(call("preview").state === "private" && !Captions.line && !Captions.lastKey, "screen share")
                break
            case 8:
                if (Captions.job.running) return
                WidgetPrefs.publishShare("idle")
                call("start:77-0123456789abcdef:auto:ru")
                break
            case 9:
                if (Captions.job.running || Captions.active) return
                verify(Captions.state === "gone" && !Captions.lastKey, "disconnected stream")
                Captions.expiry.triggered()
                verify(!Captions.line, "caption expiration")
                console.log("Captions overlay passed")
                Qt.quit()
            }
            ++step
        }
        onTriggered: {
            try { run() }
            catch(e) { console.error(e,e.stack); Qt.quit() }
        }
    }
}
