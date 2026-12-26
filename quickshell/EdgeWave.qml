pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Wayland
import "WidgetArt.js" as Art

PanelWindow {
    id: edge
    required property var modelData
    screen: modelData
    readonly property var levels: WidgetPrefs.edgeWave && WidgetFeeds.wavePlaying ? WidgetFeeds.levels : []
    visible: levels.length > 0
    anchors { bottom: true; left: true; right: true }
    margins.bottom: Theme.barPosition === "bottom" ? Theme.barHeight + 3 : 3
    implicitHeight: 52
    exclusiveZone: 0
    exclusionMode: ExclusionMode.Ignore
    color: "transparent"
    mask: Region {}
    focusable: false
    WlrLayershell.layer: WlrLayer.Bottom
    WlrLayershell.namespace: "kiroshi-edge-wave"
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
    FontMetrics {
        id: metrics
        font.family: WidgetPrefs.asciiFont
        font.pixelSize: 11
    }
    readonly property int columns: Math.max(2, Math.floor((width-12)/Math.max(1,metrics.advanceWidth("█"))))
    readonly property var rows: Art.wave(levels, columns)
    Column {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom
        Repeater {
            model: 4
            Text {
                required property int index
                height: 12
                text: edge.rows[index] || ""
                textFormat: Text.PlainText
                font: metrics.font
                color: WidgetPrefs.asciiColor || Theme.accent
                opacity: 1-index*0.13
            }
        }
    }
}
