import QtQuick
import QtTest
import Quickshell

// Staged with isolated configuration, local image and fake qs/mmsg peers.
ShellRoot {
    id: suite
    property int step: 0
    property int ticks: 0
    property string earlier: ""
    function check(condition, label) {
        if (!condition) throw new Error(label)
    }
    function findItem(item, name) {
        if (item.objectName === name) return item
        for (const child of item.children) {
            const found = findItem(child, name)
            if (found) return found
        }
        return null
    }
    SettingsGuard { id: guard }
    QtObject {
        id: windows
        property bool failed: false
        property bool ready: false
        property var clients: []
    }
    WindowRouter { id: routing; feed: windows; restoring: false }
    TestEvent { id: mouse }
    QtObject {
        id: ctrl
        property var frame: ({image: "file://"+Quickshell.env("HOME")+"/image.ppm",pw:400,ph:200,edits:0})
        property bool waiting: false
        property bool failed: false
        property string message: ""
        property var action: null
        property bool done: false
        function finish() { done = true }
        function request(value) { action = JSON.parse(value) }
    }
    FloatingWindow {
        implicitWidth: 1050
        implicitHeight: 600
        ScreenshotEditor { id: editor; anchors.fill: parent; controller: ctrl }
    }
    function advance() {
        if (++ticks > 70) throw new Error("timeout at step " + step + " · " + guard.notice)
        if (!WidgetPrefs.settingsLoaded || !editor.ready || guard.busy || !Quickshell.screens.length) return
        switch (step) {
        case 0: {
            const image = findItem(editor,"editImage")
            const button = findItem(editor,"edit-crop")
            mouse.mouseClick(button,button.width/2,button.height/2,Qt.LeftButton,0,1)
            check(editor.selectedTool === "crop","switch tool")
            mouse.mousePress(image,image.width/4,image.height/4,Qt.LeftButton,0,1)
            mouse.mouseMove(image,image.width*0.75,image.height*0.75,5,Qt.LeftButton,0)
            mouse.mouseRelease(image,image.width*0.75,image.height*0.75,Qt.LeftButton,0,1)
            check(ctrl.action && ctrl.action.op === "crop" && ctrl.action.box.every((x,i) =>
                Math.abs(x-(i<2 ? 0.25 : 0.75)) < .01),"normalized image coordinates")
            WidgetPrefs.changeGuard = guard
            WidgetPrefs.save("barStyle","compact")
            break
        }
        case 1:
            if (!guard.pending) return
            check(WidgetPrefs.barStyle === "compact" && guard.seconds > 0,"guard applied")
            earlier = guard.token
            WidgetPrefs.save("barFrame","rounded")
            break
        case 2:
            if (guard.token === earlier) return
            check(WidgetPrefs.barFrame === "rounded" && guard.pending,"second revision")
            guard.finish("revert")
            break
        case 3:
            if (guard.pending) return
            check(WidgetPrefs.barStyle === "classic" && WidgetPrefs.barFrame === "flat","guard reverted")
            WidgetPrefs.save("barStyle","spacious")
            break
        case 4:
            if (!guard.pending) return
            guard.finish("keep")
            break
        case 5: {
            if (guard.pending) return
            check(WidgetPrefs.barStyle === "spacious","guard kept")
            const active = Quickshell.screens[0].name
            windows.clients = [{id:101,app:"chat",output:"DP-1",tags:[1],visible:false}]
            windows.ready = true
            windows.clients = windows.clients.concat([{id:102,app:"chat",output:"DP-1",tags:[3],visible:false},
                 {id:103,app:"other",output:active,tags:[1],full:true,visible:true,visibilityKnown:true}])
            break
        }
        case 6:
            if (!WidgetPrefs.coveredOutputs.length) return
            check(!WidgetPrefs.enabled("cpu"),"covered screen inactive")
            windows.clients = windows.clients.slice()
            windows.failed = true
            break
        case 7:
            check(WidgetPrefs.enabled("cpu"),"widget restored after IPC loss")
            console.log("Workstation checks passed")
            Qt.quit()
            break
        }
        step++
    }

    Timer {
        interval: 95
        running: true
        repeat: true
        onTriggered: {
            try { suite.advance() }
            catch(e) { console.error(e,e.stack); Qt.quit() }
        }
    }
}
