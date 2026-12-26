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
        id: screenTool
        mode: "edit"
        implicitWidth: 1080
        implicitHeight: 720
        onDismissed: {
            if (suite.step === 4) console.log("Screenshot editor passed")
            Qt.quit()
        }
    }
    function item(parent, name) {
        if (parent.objectName === name) return parent
        for (const child of parent.children) {
            const match = item(child,name)
            if (match) return match
        }
        return null
    }
    function run() {
        if (++ticks > 50 || screenTool.failed) throw new Error("editor step "+step+" "+screenTool.message)
        const image = item(screenTool.contentItem, "editImage")
        if (screenTool.waiting || !screenTool.frame || !image || image.status !== Image.Ready) return
        const frame = screenTool.frame
        switch (step) {
        case 0: {
            const cover = item(screenTool.contentItem, "edit-cover")
            mouse.mouseClick(cover,cover.width/2,cover.height/2,Qt.LeftButton,0,1)
            mouse.mousePress(image,image.width/4,image.height/4,Qt.LeftButton,0,1)
            mouse.mouseMove(image,image.width*.75,image.height*.75,1,Qt.LeftButton,0)
            mouse.mouseRelease(image,image.width*.75,image.height*.75,Qt.LeftButton,0,1)
            break
        }
        case 1:
            if (frame.edits !== 1) throw new Error("missing edited preview")
            screenTool.request(JSON.stringify({op:"copy"}))
            break
        case 2:
            if (!screenTool.message.includes("PNG")) throw new Error("missing copy acknowledgement")
            screenTool.request(JSON.stringify({op:"save"}))
            break
        case 3:
            if (!screenTool.message.includes(".png")) throw new Error("missing saved file name")
            step = 4
            screenTool.finish()
            return
        }
        ++step
    }
    Timer {
        running: true; repeat: true; interval: 100
        onTriggered: {
            try { suite.run() }
            catch(e) { console.error(e,e.stack); Qt.quit() }
        }
    }
}
