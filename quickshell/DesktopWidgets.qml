pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Wayland

PanelWindow {
    id: desktop
    required property var modelData
    screen: modelData

    readonly property var corners: [1, 2, 3, 4].map(
        position => WidgetPrefs.desktopWidgetsEnabled
            ? WidgetPrefs.widgetZones[position] : [])
    readonly property bool usesLeft: corners[0].length > 0 || corners[2].length > 0
    readonly property bool usesRight: corners[1].length > 0 || corners[3].length > 0
    readonly property bool usesTop: corners[0].length > 0 || corners[1].length > 0
    readonly property bool usesBottom: corners[2].length > 0 || corners[3].length > 0

    visible: usesLeft || usesRight
    anchors { left: desktop.usesLeft; right: desktop.usesRight; top: desktop.usesTop; bottom: desktop.usesBottom }
    margins {
        left: 16; right: 16
        top: Theme.barPosition === "top" ? Theme.barHeight + 14 : 16
        bottom: Theme.barPosition === "bottom" ? Theme.barHeight + 14 : 16
    }
    implicitWidth: Math.max(1, topLeft.implicitWidth, topRight.implicitWidth,
                            bottomLeft.implicitWidth, bottomRight.implicitWidth)
    implicitHeight: Math.max(1, topLeft.implicitHeight, topRight.implicitHeight,
                             bottomLeft.implicitHeight, bottomRight.implicitHeight)
    exclusiveZone: 0
    color: "transparent"
    mask: Region {}
    WlrLayershell.layer: WlrLayer.Bottom
    WlrLayershell.namespace: "kiroshi-desktop-widgets"
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

    component CornerGrid: Grid {
        id: grid
        required property var items
        required property var outputScreen
        readonly property int rowsAvailable: Math.max(1, Math.floor((outputScreen.height - 80) / 155))
        columns: Math.max(1, Math.ceil(items.length / rowsAvailable))
        spacing: 6
        Repeater {
            model: grid.items
            DesktopCard {
                required property var modelData
                kind: modelData[0]
                caption: modelData[1]
                output: grid.outputScreen.name
            }
        }
    }

    CornerGrid { id: topLeft; anchors.top: parent.top; anchors.left: parent.left; items: desktop.corners[0]; outputScreen: desktop.modelData }
    CornerGrid { id: topRight; anchors.top: parent.top; anchors.right: parent.right; items: desktop.corners[1]; outputScreen: desktop.modelData }
    CornerGrid { id: bottomLeft; anchors.bottom: parent.bottom; anchors.left: parent.left; items: desktop.corners[2]; outputScreen: desktop.modelData }
    CornerGrid { id: bottomRight; anchors.bottom: parent.bottom; anchors.right: parent.right; items: desktop.corners[3]; outputScreen: desktop.modelData }
}
