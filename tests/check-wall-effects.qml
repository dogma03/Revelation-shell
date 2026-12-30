import QtQuick
import Quickshell

ShellRoot {
    id: test
    property int step: 0
    property bool saving: false
    readonly property var names: ["base","low","high","silent","clock"]
    FloatingWindow {
        implicitWidth: 720
        implicitHeight: 432
        visible: true
        Item {
            id: scene
            anchors.fill: parent
            Image {
                anchors.fill: parent
                source: field.wallpaperPicture.source
                fillMode: Image.PreserveAspectCrop
            }
            WallpaperField {
                id: field
                anchors.fill: parent
                pointerEnabled: false
                clockEnabled: test.step === 4
                musicEnabled: true
                levels: Array.from({length:20},(_,i) => (test.step === 1 && i<8 || test.step === 2 && i>=12) ? 8 : 0)
            }
        }
    }
    Timer {
        interval: 205
        repeat: true
        running: true
        onTriggered: {
            if (!field.grid || test.saving) return
            test.saving = true
            scene.grabToImage(result => {
                if (!result.saveToFile(Quickshell.env("HOME")+"/"+test.names[test.step]+".png")) throw new Error("write")
                test.saving = false
                if (++test.step >= test.names.length) {
                    console.log("Wallpaper renders passed")
                    Qt.quit()
                }
            })
        }
    }
    Timer { interval: 4500; running:true; onTriggered: Qt.quit() }
}
