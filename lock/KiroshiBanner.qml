import QtQuick
import "Wordmark.js" as Wordmark

Canvas {
    id: banner
    required property real availableWidth
    property int styleIndex: 0
    property bool animated: false
    property var sceneColors: Wordmark.colors
    property int fieldIndex: Wordmark.nextField()
    readonly property var points: Wordmark.cells(styleIndex)
    property real frame: 0
    property int take: Math.floor(Math.random() * 5)
    implicitWidth: availableWidth
    implicitHeight: Math.ceil(availableWidth * 0.19)
    Accessible.role: Accessible.StaticText
    Accessible.name: "REVELATION"
    onFrameChanged: requestPaint()
    onSceneColorsChanged: requestPaint()
    onStyleIndexChanged: requestPaint()
    onAnimatedChanged: requestPaint()
    onPaint: Wordmark.paint(getContext("2d"), width, height, points, frame, take, animated, fieldIndex, sceneColors, styleIndex)
}
