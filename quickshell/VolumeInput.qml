import QtQuick

MouseArea {
    id: input
    signal openMenu()
    signal action(string command)
    acceptedButtons: Qt.LeftButton | Qt.RightButton
    cursorShape: Qt.PointingHandCursor
    property real remainder: 0
    onExited: remainder = 0
    onClicked: mouse => {
        if (mouse.button === Qt.RightButton)
            action("mute")
        else
            openMenu()
    }
    onWheel: event => {
        const delta = event.angleDelta.y ? event.angleDelta.y / 120 : event.pixelDelta.y / 30
        event.accepted = delta !== 0
        if (!delta)
            return
        remainder += delta
        const steps = Math.trunc(remainder)
        remainder -= steps
        for (let i = 0; i < Math.abs(steps); ++i)
            action(steps > 0 ? "up" : "down")
    }
}
