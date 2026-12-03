import QtQuick
import "Wordmark.js" as Wordmark

Canvas {
    id: banner
    required property real availableWidth
    property bool animated: false
    property var sceneColors: Wordmark.colors
    property int fieldIndex: Wordmark.nextField()
    readonly property var points: Wordmark.cells()
    property int frame: 0
    property int take: Math.floor(Math.random() * 5)
    implicitWidth: availableWidth
    implicitHeight: Math.ceil(availableWidth * 0.19)
    Accessible.role: Accessible.StaticText
    Accessible.name: "KIROSHI"
    Timer {
        interval: 85
        running: banner.visible && banner.animated
        repeat: true
        onTriggered: {
            banner.frame = (banner.frame + 1) % 140
            if (!banner.frame) {
                banner.take = (banner.take + 1 + Math.floor(Math.random() * 4)) % 5
                banner.fieldIndex = Wordmark.nextField(banner.fieldIndex)
            }
            banner.requestPaint()
        }
    }
    onAnimatedChanged: requestPaint()
    onPaint: Wordmark.paint(getContext("2d"), width, height, points, frame, take, animated, fieldIndex, sceneColors)
}
