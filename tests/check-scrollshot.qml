import QtQuick
import QtTest
import Quickshell

ShellRoot {
    id: suite
    property int step: 0
    property int ticks: 0
    TestEvent { id: mouse }
    FloatingWindow { implicitWidth: 16; implicitHeight: 16 }
    ScreenTool {
        id: tool
        mode: "scroll"
        onDismissed: {
            if (suite.step === 4) console.log("Scroll capture passed")
            Qt.quit()
        }
    }
    function item(name, parent = tool.contentItem) {
        if (parent.objectName === name) return parent
        for (const child of parent.children) {
            const match = item(name, child)
            if (match) return match
        }
        return null
    }
    function run() {
        if (++ticks > 150 || tool.failed)
            throw new Error("scroll step "+step+" "+tool.message+" "+JSON.stringify(tool.frame))
        if (tool.waiting || !tool.frame) return
        const frame = tool.frame
        switch (step) {
        case 0: {
            if (!tool.scrolling || frame.count < 3) return
            const done = item("scrollDone")
            if (item("scrollStrip").covered < 47 || frame.ph !== 1190 || !done.visible)
                throw new Error("capture geometry")
            mouse.mouseClick(done, done.width/2, done.height/2, Qt.LeftButton, 0, 1)
            break
        }
        case 1: {
            if (!tool.editing || item("editImage")?.status !== Image.Ready) return
            if (!frame.longShot || frame.frames !== 3 || frame.ph !== 1190 || item("scrollStrip"))
                throw new Error("editor transition")
            item("editZoom").clicked()
            break
        }
        case 2: {
            const viewport = item("editViewport")
            if (!viewport.interactive || viewport.contentHeight <= viewport.height)
                throw new Error("fit width")
            tool.request(JSON.stringify({op:"copy"}))
            break
        }
        case 3:
            if (!tool.message.includes("PNG")) throw new Error("copy")
            step = 4
            tool.finish()
            return
        }
        ++step
    }
    Timer {
        running: true; repeat: true; interval: 55
        onTriggered: {
            try { suite.run() }
            catch(e) { console.error(e, e.stack); Qt.quit() }
        }
    }
}
