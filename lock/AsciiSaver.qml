pragma ComponentBehavior: Bound
import QtQuick
import "Patterns.js" as Patterns

Rectangle {
    id: saver
    color: "#0c100f"

    property int pattern: Patterns.randomPattern()
    property int frame: 0
    readonly property int columns: Math.min(100, Math.ceil(width / 10))
    readonly property int rows: Math.min(42, Math.ceil(height / 18))

    Timer {
        interval: 180
        running: saver.visible && !WidgetPrefs.savingPower
        repeat: true
        onTriggered: {
            saver.frame = (saver.frame + 1) % 140
            if (!saver.frame) saver.pattern = Patterns.randomPattern(saver.pattern)
            scene.requestPaint()
        }
    }
    Canvas {
        id: scene
        anchors.centerIn: parent
        width: saver.columns * 10
        height: saver.rows * 18
        scale: width && height ? Math.max(saver.width / width, saver.height / height) : 1
        opacity: 0.74
        onPaint: Patterns.paint(getContext("2d"), saver.pattern, saver.frame, saver.columns, saver.rows)
    }
    KiroshiBanner {
        anchors.centerIn: parent
        availableWidth: Math.max(1, Math.min(saver.width * 0.9, saver.height * 2.1, 1150))
        height: Math.min(saver.height, availableWidth * 0.49)
        sceneColors: Patterns.paletteFor(saver.pattern)
        animated: !WidgetPrefs.savingPower
    }
}
