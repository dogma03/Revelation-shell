import QtQuick

Timer {
    required property var screenFace
    readonly property var saver: screenFace.screensaver
    property real last: 0
    property int step: 0
    interval: 265
    running: true
    repeat: true
    function check(ok,reason) { if (!ok) throw new Error(reason) }
    onTriggered: {
        switch (step++) {
        case 0:
            check(saver.photoActive && !saver.galleryVisible,"photo selected")
            check(saver.testPhoto.grid.batches.reduce((n,batch) => n+batch.length,0) === 64*24,"each glyph scheduled")
            check(!saver.testPhoto.decode('{"version":1,"cols":1,"rows":1,"cells":"1ffz010"}'),"invalid colors rejected")
            last = saver.testPhoto.elapsed
            break
        case 1:
            check(saver.testPhoto.elapsed > last,"animation advances")
            saver.paused = true
            last = saver.testPhoto.elapsed
            break
        case 2:
            check(saver.testPhoto.elapsed === last,"pause")
            saver.replay()
            check(!saver.paused && saver.testPhoto.elapsed === 0,"replay")
            saver.browse(0,1)
            break
        case 3:
            check(!saver.photoActive && saver.galleryVisible,"browse gallery")
            saver.replay()
            break
        case 4:
            check(saver.photoActive,"return from gallery")
            WidgetPrefs.save("presenting",true)
            break
        case 5:
            check(!saver.photoActive && !saver.testPhoto && saver.galleryVisible,"no private scene while presenting")
            WidgetPrefs.save("presenting",false)
            screenFace.awake = true
            break
        case 6:
            check(!saver.testPhoto && screenFace.awake,"release on wake")
            screenFace.awake = false
            break
        case 7:
            check(saver.photoActive,"reload on idle")
            WidgetPrefs.save("asciiEnabled",false)
            break
        case 8:
            check(saver.galleryVisible && !saver.testPhoto,"master switch")
            console.log("Photo check OK")
            Qt.quit()
        }
    }
}
