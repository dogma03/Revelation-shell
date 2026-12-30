pragma ComponentBehavior: Bound
import QtQuick

// The original text always owns layout and accessibility. Only its paint
// changes, so a line break cannot move an action under the pointer.
Text {
    id: original
    property color ink: Theme.fg
    property bool critical: false
    property int step: 0
    readonly property bool animate: WidgetPrefs.asciiNotifications && !WidgetPrefs.savingPower && !critical
    color: pulse.running ? "transparent" : ink
    textFormat: Text.PlainText
    function begin() {
        pulse.stop()
        if (!animate || !text) return
        step = 0
        pulse.start()
    }
    onAnimateChanged: if (!animate) pulse.stop()
    onTextChanged: begin()
    Component.onCompleted: begin()
    Timer {
        id: pulse
        interval: Math.round(42 / WidgetPrefs.asciiSpeed)
        repeat: true
        onTriggered: if (++original.step >= 8) stop()
    }
    Text {
        anchors.fill: parent
        visible: pulse.running
        clip: true
        font: original.font
        lineHeight: original.lineHeight
        maximumLineCount: original.maximumLineCount
        elide: original.elide
        wrapMode: original.wrapMode
        color: original.ink
        textFormat: Text.PlainText
        Accessible.ignored: true
        text: {
            if (!visible) return ""
            const s = Array.from(original.text.slice(0,224))
            const boundary = Math.floor(s.length * original.step/8)
            const glyphs = WidgetPrefs.asciiSymbols
            return s.map((ch,i) => i < boundary || /\s/.test(ch) ? ch
                : glyphs[(i*11 + original.step*3) % glyphs.length]).join("")
        }
    }
}
