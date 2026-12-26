pragma ComponentBehavior: Bound
import QtQuick

Rectangle {
    id: card
    required property var controller
    readonly property var frame: controller.frame
    readonly property bool pinned: controller.pinned
    readonly property real maxWidth: Math.max(80,controller.width - 36)
    readonly property real maxHeight: Math.max(80,controller.height - 144)
    property real zoom: 1
    readonly property real fit: Math.min(maxWidth/frame.w,maxHeight/frame.h)
    readonly property real ratio: Math.min(fit, Math.max(0.1, zoom))
    readonly property real imageWidth: Math.max(1,Math.round(frame.w*ratio))
    readonly property real imageHeight: Math.max(1,Math.round(frame.h*ratio))
    width: Math.min(maxWidth,Math.max(imageWidth,pinned ? 108 : 368))+16
    height: imageHeight + (pinned ? 44 : 111)
    color: Theme.surface
    border.color: Theme.accent
    function clamp() {
        x = Math.max(0,Math.min(controller.width-width,x))
        y = Math.max(0,Math.min(controller.height-height,y))
    }
    function changeSize(delta) {
        zoom = Math.max(0.15,Math.min(fit,ratio*delta))
        clamp()
    }
    Component.onCompleted: {
        x = frame.x - controller.screen.x + (frame.w-width)/2
        y = frame.y - controller.screen.y - 34
        clamp()
    }
    onPinnedChanged: Qt.callLater(clamp)
    Connections {
        target: card.controller
        function onWidthChanged() { card.clamp() }
        function onHeightChanged() { card.clamp() }
    }
    component Caption: Text {
        color: Theme.fg
        font.family: Theme.mono
        font.pixelSize: 12
        textFormat: Text.PlainText
        elide: Text.ElideRight
    }
    component Action: Rectangle {
        id: action
        required property string label
        signal clicked()
        height: 26
        width: title.implicitWidth+22
        enabled: !card.controller.waiting
        opacity: enabled ? 1 : 0.45
        color: hover.hovered ? Theme.accent : Theme.bg
        border.color: Theme.line
        Caption {
            id: title
            anchors.centerIn: parent
            text: action.label
            color: hover.hovered ? Theme.bg : Theme.fg
        }
        TapHandler { onTapped: action.clicked() }
        HoverHandler { id: hover; cursorShape: Qt.PointingHandCursor }
    }
    MouseArea {
        // Consume clicks in the card margins so they never dismiss a scan.
        anchors.fill: parent
        onWheel: wheel => card.changeSize(wheel.angleDelta.y>0 ? 1.2 : 1/1.2)
    }
    Caption {
        x: 10; y: 9
        width: parent.width-84
        text: card.pinned ? "⠿  " + card.frame.w + " × " + card.frame.h
            : "REVELATION  //  " + card.frame.w + " × " + card.frame.h
        color: Theme.accent
    }
    MouseArea {
        x: 0; y: 0; height: 33
        width: parent.width - 78
        drag.target: card
        drag.minimumX: 0; drag.maximumX: card.controller.width-card.width
        drag.minimumY: 0; drag.maximumY: card.controller.height-card.height
        cursorShape: pressed ? Qt.ClosedHandCursor : Qt.OpenHandCursor
    }
    Row {
        anchors.right: parent.right; anchors.rightMargin: 5
        y: 4; spacing: 4
        Action { label: card.pinned ? "↙" : "↗"; onClicked: card.controller.pinned = !card.pinned }
        Action { label: "×"; enabled: true; onClicked: card.controller.finish() }
    }
    Image {
        id: picture
        anchors.horizontalCenter: parent.horizontalCenter
        y: 35
        width: Math.min(card.width-16,card.imageWidth)
        height: card.imageHeight
        source: card.frame.image
        smooth: card.ratio < 1
        cache: false
        asynchronous: true
        onStatusChanged: if (status === Image.Error) card.controller.feedback({error:"capture"})
        MouseArea {
            anchors.fill: parent
            cursorShape: card.pinned ? (pressed ? Qt.ClosedHandCursor : Qt.OpenHandCursor) : Qt.CrossCursor
            drag.target: card.pinned ? card : null
            drag.minimumX: 0; drag.maximumX: card.controller.width-card.width
            drag.minimumY: 0; drag.maximumY: card.controller.height-card.height
            onClicked: mouse => {
                if (!card.pinned) card.controller.request("color " + mouse.x/width + " " + mouse.y/height)
            }
            onWheel: wheel => card.changeSize(wheel.angleDelta.y>0 ? 1.2 : 1/1.2)
        }
    }
    Row {
        visible: !card.pinned
        anchors.horizontalCenter: parent.horizontalCenter
        y: picture.y+picture.height+9
        spacing: 6
        Action { label: WidgetPrefs.label("Текст","Text"); onClicked: card.controller.request("text") }
        Action { label: "QR"; onClicked: card.controller.request("qr") }
        Action { label: WidgetPrefs.label("Закрепить","Pin"); onClicked: card.controller.pinned = true }
        Action { label: "−"; onClicked: card.changeSize(1/1.2) }
        Action { label: "+"; onClicked: card.changeSize(1.2) }
    }
    Caption {
        anchors.bottom: parent.bottom
        anchors.bottomMargin: 9
        x: 9; width: parent.width-18
        horizontalAlignment: Text.AlignHCenter
        visible: !card.pinned
        text: card.controller.message || WidgetPrefs.label("Клик по снимку копирует цвет · Esc", "Click the image to copy a color · Esc")
        color: card.controller.failed ? Theme.warn : card.controller.message ? Theme.accent : Theme.muted
    }
}
