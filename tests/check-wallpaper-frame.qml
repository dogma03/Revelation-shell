import QtQuick
import QtTest
import Quickshell

// Render both consumers of the same cached frame in a regular offscreen window.
// No desktop screenshots, layer surfaces or session lock are needed.
ShellRoot {
    id: test
    property int saved: 0
    property bool sampled: false
    property bool moved: false
    function capture(item,name) {
        item.grabToImage(result => {
            if (!result.saveToFile(Quickshell.env("HOME")+"/"+name+".png")) throw new Error(name)
            if (++test.saved === 2) Qt.quit()
        })
    }
    TestEvent { id: mouse }
    FloatingWindow {
        implicitWidth: 720
        implicitHeight: 216
        visible: true
        WallpaperTransition {
            id: intro
            width: 360; height: 216
            firstFrame: ({w:30,h:12,chars:Array(360).fill("A"),inks:Array(360).fill(0)})
            layout: ({width:360,height:216,cw:12,ch:18})
            palette: ["#ff00aa"]
            mosaic: false
            backdrop: "black"
            dpr: 1
            onPhaseChanged: {
                // After the image dissolved but before the destination appears.
                if (phase > 0.46 && phase < 0.62 && !test.sampled) {
                    test.sampled = true
                    test.capture(intro,"particles")
                }
            }
        }
        WallpaperField {
            id: field
            x: 360; width: 360; height: 216
        }
    }
    Timer {
        running: true; interval: 100
        onTriggered: mouse.mouseMove(field,180,108,5,Qt.NoButton,0)
    }
    Timer {
        running: true; repeat: true; interval: 60
        onTriggered: if (field.hovering && field.strength === 1 && !test.moved) {
            test.moved = true
            test.capture(field,"patch")
        }
    }
    Timer {
        interval: 3000; running: true
        onTriggered: {
            console.warn("Capture timed out",test.saved,field.hovering,field.strength,field.center,intro.phase)
            Qt.quit()
        }
    }
}
