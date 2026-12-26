pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Wayland

// Four small input-transparent surfaces avoid an output-sized overlay.
PanelWindow {
    id: corner
    required property int modelData
    required property var client
    required property color ink
    readonly property var output: Quickshell.screens.find(s => s.name === client?.output) || null
    readonly property bool rightEdge: modelData === 1 || modelData === 2
    readonly property bool bottomEdge: modelData >= 2
    readonly property int left: output && client ? Math.round(client.x-output.x+(rightEdge ? client.w-23 : 0)) : 0
    readonly property int top: output && client ? Math.round(client.y-output.y+(bottomEdge ? client.h-23 : 0)) : 0
    screen: output
    visible: !!output && !!client && client.w > 48 && client.h > 48
        && left >= 0 && top >= 0 && left+23 <= output.width && top+23 <= output.height
    anchors { top: true; left: true }
    margins { left: Math.max(0,corner.left); top: Math.max(0,corner.top) }
    implicitWidth: 23
    implicitHeight: 23
    color: "transparent"
    exclusionMode: ExclusionMode.Ignore
    mask: Region {}
    focusable: false
    WlrLayershell.layer: WlrLayer.Top
    WlrLayershell.namespace: "kiroshi-frame"
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
    FrameMark {
        anchors.fill: parent
        rotation: corner.modelData*90
        style: WidgetPrefs.borderCorners
        ink: Theme.wal.blend(corner.ink,Theme.fg,0.36)
        stroke: Math.max(2, Math.min(5,WidgetPrefs.borderWidth+1))
        opacity: WidgetPrefs.borderOpacity
    }
}
