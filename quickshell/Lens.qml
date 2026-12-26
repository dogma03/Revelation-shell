pragma ComponentBehavior: Bound
import QtQuick

// A single frame avoids feeding the overlay back into subsequent captures.
// Keep the source resolution and sample pixels with nearest-neighbour scaling.
Item {
    id: lens
    required property var controller
    property int zoom: 4
    readonly property real localX: follow.containsMouse ? follow.mouseX
        : controller.frame.cursorX !== null ? controller.frame.cursorX-controller.screen.x : width/2
    readonly property real localY: follow.containsMouse ? follow.mouseY
        : controller.frame.cursorY !== null ? controller.frame.cursorY-controller.screen.y : height/2
    MouseArea {
        id: follow
        anchors.fill: parent
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        hoverEnabled: true
        cursorShape: Qt.CrossCursor
        onWheel: wheel => lens.zoom = Math.max(2, Math.min(12, lens.zoom+(wheel.angleDelta.y > 0 ? 1 : -1)))
        onClicked: lens.controller.finish()
    }
    Rectangle {
        id: loupe
        width: Math.min(278,lens.width)
        height: Math.min(224,lens.height)
        x: Math.max(0, Math.round(lens.localX + (lens.localX+width+30>lens.width ? -width-22 : 22)))
        y: Math.max(0, Math.min(lens.height-height,Math.round(lens.localY-height/2)))
        color: Theme.bg
        border.color: Theme.accent
        border.width: 2
        Item {
            id: glass
            x: 3; y: 3
            width: parent.width-6
            height: parent.height-36
            clip: true
            Image {
                source: lens.controller.frame.image
                cache: false
                smooth: false
                asynchronous: true
                width: lens.width*lens.zoom
                height: lens.height*lens.zoom
                x: Math.round(glass.width/2-(Math.floor(lens.localX)+0.5)*lens.zoom)
                y: Math.round(glass.height/2-(Math.floor(lens.localY)+0.5)*lens.zoom)
                onStatusChanged: if (status === Image.Error) lens.controller.finish()
            }
            Repeater {
                model: 4
                Rectangle {
                    id: tick
                    required property int index
                    width: 25
                    height: 3
                    color: "#b0000000"
                    x: glass.width/2
                    y: glass.height/2-1
                    transformOrigin: Item.Left
                    rotation: index*90
                    transform: Translate { x: (lens.zoom/2+3)*Math.round(Math.cos(Math.PI*tick.index/2))
                        y: (lens.zoom/2+3)*Math.round(Math.sin(Math.PI*tick.index/2)) }
                    Rectangle { y: 1; width: parent.width; height: 1; color: Theme.accent }
                }
            }
        }
        Text {
            anchors.left: parent.left; anchors.leftMargin: 11
            anchors.bottom: parent.bottom; anchors.bottomMargin: 9
            text: "[" + lens.zoom + "×]  X " + Math.floor(lens.localX+lens.controller.screen.x)
                + "  Y " + Math.floor(lens.localY+lens.controller.screen.y)
            font.family: Theme.mono; font.pixelSize: 12
            color: Theme.fg
        }
        Text {
            anchors.right: parent.right; anchors.rightMargin: 11
            anchors.bottom: parent.bottom; anchors.bottomMargin: 9
            text: "ESC"
            font.family: Theme.mono; font.pixelSize: 12
            color: Theme.muted
        }
    }
}
