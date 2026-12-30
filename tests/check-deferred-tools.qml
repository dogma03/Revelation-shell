import QtQuick
import Quickshell
ShellRoot {
    Bar { id: bar; modelData: Quickshell.screens[0]; implicitWidth: 1440 }
    ToolWindows { id: hub }
    Timer {
        interval: 220
        repeat: true
        running: true
        property int step: 0
        function check(ok, msg) { if (!ok) { Qt.quit(); throw new Error(msg) } }
        onTriggered: {
            const tray = bar.testTray
            switch (step++) {
            case 0:
                check(!hub.testBoard && !hub.testEditor && !hub.probes.length, "initially unloaded")
                check(tray && !tray.popup.item, "dormant tray")
                tray.popup.active = true
                hub.open("edit")
                break
            case 1:
                check(hub.testEditor.item.mode === "edit", "editor")
                check(tray.popup.item && tray.popup.item.visible && bar.openTrayItem === tray, "open tray")
                tray.popup.item.visible = false
                hub.testEditor.item.dismissed()
                break
            case 2:
                check(!hub.testEditor && !hub.mode && !tray.popup.item && !bar.openTrayItem, "release")
                hub.open("overview")
                break
            case 3:
                check(hub.testBoard.item.feed && !hub.testBoard.item.activity, "overview")
                hub.testBoard.item.dismissed()
                hub.open("inspect")
                break
            case 4:
                check(!hub.testBoard && hub.probes[0].item.modelData === Quickshell.screens[0], "probe")
                hub.probes[0].item.dismissed()
                hub.open("hold")
                break
            case 5:
                check(!hub.probes.length && hub.testEditor.item.mode === "hold", "hold")
                hub.open("release")
                break
            case 6:
                check(!hub.testEditor && !hub.mode, "released")
                check(hub.open("scroll") === "ok", "scroll command")
                break
            case 7:
                check(hub.testEditor.item.mode === "scroll", "scroll worker")
                WidgetPrefs.publishShare("sharing")
                break
            default:
                check(!hub.testEditor && !hub.mode && hub.open("scroll") === "private", "close on presentation")
                console.log("Deferred views passed")
                Qt.quit()
            }
        }
    }
}
