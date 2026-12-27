pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Wayland

PanelWindow {
    id: desktop
    required property var modelData
    screen: modelData || null

    readonly property bool covered: !modelData || WidgetPrefs.coveredOutputs.includes(modelData.name)
    readonly property var corners: {
        if (!modelData || covered) return [[],[],[],[]]
        const zones = WidgetPrefs.zonesFor(modelData.name)
        // Only IDs affect placement. Changing language must update captions
        // in place without restarting charts, artwork or their timers.
        return [1,2,3,4].map(position => zones[position]
            .filter(item => WidgetPrefs.widgetAllowed(item[0])).map(item => item[0]))
    }
    readonly property bool usesLeft: corners[0].length > 0 || corners[2].length > 0
    readonly property bool usesRight: corners[1].length > 0 || corners[3].length > 0
    readonly property bool usesTop: corners[0].length > 0 || corners[1].length > 0
    readonly property bool usesBottom: corners[2].length > 0 || corners[3].length > 0

    readonly property bool interactive: !covered && WidgetPrefs.asciiRepel && !Sys.telemetry.history.locked
    readonly property bool effectsAllowed: !covered && !Sys.telemetry.history.locked
        && WidgetPrefs.wallpaperVisible(modelData.name)
    readonly property bool clock: effectsAllowed && WidgetPrefs.asciiClock
    readonly property bool music: effectsAllowed && WidgetPrefs.asciiMusic && WidgetFeeds.wavePlaying
    readonly property bool fullDesktop: interactive || clock || music
    readonly property int topInset: Theme.barPosition === "top" ? Theme.barHeight + 14 : 16
    readonly property int bottomInset: (Theme.barPosition === "bottom" ? Theme.barHeight + 14 : 16) + (WidgetPrefs.edgeWave ? 52 : 0)
    visible: fullDesktop || usesLeft || usesRight
    anchors {
        left: desktop.fullDesktop || desktop.usesLeft
        right: desktop.fullDesktop || desktop.usesRight
        top: desktop.fullDesktop || desktop.usesTop
        bottom: desktop.fullDesktop || desktop.usesBottom
    }
    margins {
        left: desktop.fullDesktop ? 0 : 16
        right: desktop.fullDesktop ? 0 : 16
        top: desktop.fullDesktop ? 0 : desktop.topInset
        bottom: desktop.fullDesktop ? 0 : desktop.bottomInset
    }
    implicitWidth: Math.max(1, topLeft.implicitWidth, topRight.implicitWidth,
                            bottomLeft.implicitWidth, bottomRight.implicitWidth)
    implicitHeight: Math.max(1, topLeft.implicitHeight, topRight.implicitHeight,
                             bottomLeft.implicitHeight, bottomRight.implicitHeight)
    exclusiveZone: 0
    exclusionMode: fullDesktop ? ExclusionMode.Ignore : ExclusionMode.Normal
    focusable: false
    color: "transparent"
    mask: interactive ? null : emptyInput
    Region { id: emptyInput }
    Loader {
        id: field
        anchors.fill: parent
        active: desktop.fullDesktop
        sourceComponent: WallpaperField {
            pointerEnabled: desktop.interactive
            clockEnabled: desktop.clock
            musicEnabled: desktop.music
            levels: desktop.music ? WidgetFeeds.levels : []
            ink: WidgetPrefs.asciiColor || Theme.accent
        }
    }
    WlrLayershell.layer: WlrLayer.Bottom
    WlrLayershell.namespace: "kiroshi-desktop-widgets"
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

    component CornerGrid: Grid {
        id: grid
        required property int corner
        readonly property var items: desktop.corners[corner]
        readonly property var outputScreen: desktop.modelData
        // Top and bottom grids share a side. Wrap into another column before
        // a newly placed card can cover the opposite corner.
        readonly property int rowsAvailable: {
            if (!outputScreen) return 1
            const rows = Math.max(1, Math.floor((outputScreen.height-80-(WidgetPrefs.edgeWave ? 52 : 0))/155))
            const top = desktop.corners[corner%2].length
            const bottom = desktop.corners[corner%2+2].length
            if (!top || !bottom || top+bottom <= rows) return rows
            const split = Math.max(1, Math.min(rows-1, Math.round(rows*top/(top+bottom))))
            return corner < 2 ? split : Math.max(1,rows-split)
        }
        columns: Math.max(1, Math.ceil(items.length / rowsAvailable))
        spacing: 6
        Repeater {
            model: grid.items
            DesktopCard {
                required property string modelData
                kind: modelData
                caption: WidgetPrefs.widgetByKey.get(kind)?.[1] || ""
                output: grid.outputScreen?.name || ""
            }
        }
    }

    Item {
        anchors.fill: parent
        anchors.leftMargin: desktop.fullDesktop ? 16 : 0
        anchors.rightMargin: desktop.fullDesktop ? 16 : 0
        anchors.topMargin: desktop.fullDesktop ? desktop.topInset : 0
        anchors.bottomMargin: desktop.fullDesktop ? desktop.bottomInset : 0
        CornerGrid { id: topLeft; anchors.top: parent.top; anchors.left: parent.left; corner: 0 }
        CornerGrid { id: topRight; anchors.top: parent.top; anchors.right: parent.right; corner: 1 }
        CornerGrid { id: bottomLeft; anchors.bottom: parent.bottom; anchors.left: parent.left; corner: 2 }
        CornerGrid { id: bottomRight; anchors.bottom: parent.bottom; anchors.right: parent.right; corner: 3 }
    }
}
