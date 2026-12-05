pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Wayland

Scope {
    id: desktop
    required property var modelData
    Variants {
        model: [1,2,3,4]
        PanelWindow {
            id: corner
            required property int modelData
            readonly property var items: WidgetPrefs.catalog.filter(item=>WidgetPrefs.position(item)===modelData)
            screen: desktop.modelData
            visible: items.length > 0
            anchors {
                left: corner.modelData===1 || corner.modelData===3
                right: corner.modelData===2 || corner.modelData===4
                top: corner.modelData<=2
                bottom: corner.modelData>2
            }
            margins { left: 16; right: 16; top: 44; bottom: 16 }
            implicitWidth: cards.implicitWidth
            implicitHeight: cards.implicitHeight
            exclusiveZone: 0
            color: "transparent"
            mask: Region {}
            WlrLayershell.layer: WlrLayer.Bottom
            WlrLayershell.namespace: "kiroshi-desktop-widgets"
            WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
            Grid {
                id: cards
                columns: Math.min(corner.items.length || 1, Math.max(1, Math.ceil(corner.items.length / Math.max(1,Math.floor((desktop.modelData.height-80)/155)))))
                spacing: 6
                Repeater {
                    model: corner.items
                    DesktopCard {
                        required property var modelData
                        kind: modelData[0]
                        caption: modelData[1]
                        output: desktop.modelData.name
                    }
                }
            }
        }
    }
}
