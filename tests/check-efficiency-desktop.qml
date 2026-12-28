import QtQuick
import Quickshell
import Quickshell.Io

ShellRoot {
    DesktopWidgets { id: desktop; modelData: Quickshell.screens[0] }
    AsciiBacklight {
        id: light
        property var events: []
        device: Sys.telemetry.backlightDevice ? Quickshell.env("HOME") : ""
        onChanged: percent => events.push(percent)
    }
    FileView {
        id: sample
        path: Quickshell.env("HOME") + "/brightness"
        blockWrites: true
        atomicWrites: false
    }
    Timer {
        interval: 210
        repeat: true
        running: true
        property int step: 0
        function check(value, label) { if (!value) { Qt.quit(); throw new Error(label) } }
        function sides() {
            check(desktop.layers.length === 2, "two side layers")
            const left = desktop.layers.find(layer => layer.anchors.left)
            const right = desktop.layers.find(layer => layer.anchors.right)
            check(left && right && left !== right && left.visible && right.visible, "opposite sides")
            check(left.width === 252 && right.width === 252 && left.height === right.height, "fit cards")
            check(left.mask && right.mask && !left.focusable && !right.focusable, "pass through input")
        }
        onTriggered: {
            const stats = Sys.telemetry
            switch (step++) {
            case 0:
                sides()
                check(stats.backlightDevice === "/sys/class/backlight/test_panel", "selected panel")
                check(light.last === 30 && !light.events.length, "no popup on startup")
                sample.setText("90")
                WidgetPrefs.saveValues({asciiWallpaper:true, asciiClock:true})
                break
            case 1:
                check(desktop.layers.length === 1 && desktop.clock, "shared wallpaper effects")
                // The offscreen FloatingWindow only adopts its requested size on first show.
                const layer = desktop.layers[0]
                check(layer.anchors.left && layer.anchors.right && layer.anchors.top && layer.anchors.bottom
                    && layer.implicitWidth === 1920 && layer.implicitHeight === 1080, "cover screen")
                check(light.events.join() === "45", "file event")
                stats.history.locked = true
                break
            case 2:
                check(!stats.backlightDevice && light.last < 0, "stop watcher on lock")
                sample.setText("125")
                stats.history.locked = false
                WidgetPrefs.save("asciiClock",false)
                break
            case 3:
                sides()
                check(light.last === 63 && light.events.length === 1, "silent resume")
                WidgetPrefs.saveValues({asciiBrightness:false, heat:0, moon:0, radar:0, disk:0, events:0})
                break
            case 4:
                check(!stats.backlightDevice, "ignore late result when disabled")
                check(desktop.layers.length === 1 && desktop.layers[0].width === 252
                    && desktop.layers[0].anchors.left && !desktop.layers[0].anchors.right, "one occupied side")
                WidgetPrefs.save("asciiBrightness",true)
                WidgetPrefs.coveredOutputs = [desktop.modelData.name]
                break
            case 5:
                check(!desktop.layers.some(layer => layer.visible), "no covered surfaces")
                check(light.last === 63 && light.events.length === 1, "silent restart")
                console.log("Desktop surfaces passed")
                Qt.quit()
            }
        }
    }
}
