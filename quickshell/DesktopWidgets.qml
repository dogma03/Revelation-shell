pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Wayland

Scope {
    id: desktop
    required property var modelData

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

    readonly property int cardWidth: 252
    readonly property int cardGap: 6
    // Top and bottom grids share a side. Compute the wrap once for the layout
    // and for the decision whether a second surface would actually save space.
    readonly property var columnCounts: {
        const rows = Math.max(1, Math.floor(((modelData?.height || 0)-80-(WidgetPrefs.edgeWave ? 52 : 0))/155))
        const columns = [0,0,0,0]
        for (let side = 0; side < 2; ++side) {
            const top = corners[side].length
            const bottom = corners[side+2].length
            const share = top && bottom && top+bottom > rows
            const upper = share ? Math.max(1, Math.min(rows-1, Math.round(rows*top/(top+bottom)))) : rows
            const lower = share ? Math.max(1,rows-upper) : rows
            columns[side] = Math.ceil(top/upper)
            columns[side+2] = Math.ceil(bottom/lower)
        }
        return columns
    }
    readonly property int sideColumns: Math.max(columnCounts[0],columnCounts[2])
        + Math.max(columnCounts[1],columnCounts[3])
    // With software rendering, skip allocating the empty center if it is
    // at least one card wide. Keep a single surface for wallpaper effects
    // even between songs, so music playback never rebuilds the layout.
    readonly property bool split: usesLeft && usesRight && usesTop && usesBottom
        && !fullDesktop && !WidgetPrefs.asciiMusic
        && Quickshell.env("QT_QUICK_BACKEND") === "software"
        && modelData?.width - 32 >= sideColumns * (cardWidth + cardGap) + cardWidth

    component CornerGrid: Grid {
        id: grid
        required property int corner
        required property bool populated
        readonly property var items: populated ? desktop.corners[corner] : []
        readonly property var outputScreen: desktop.modelData
        columns: Math.max(1, desktop.columnCounts[corner])
        spacing: desktop.cardGap
        Repeater {
            model: grid.items
            DesktopCard {
                required property string modelData
                width: desktop.cardWidth
                kind: modelData
                caption: WidgetPrefs.widgetByKey.get(kind)?.[1] || ""
                output: grid.outputScreen?.name || ""
            }
        }
    }

    Variants {
        model: desktop.split ? [0, 1] : [0]
        delegate: PanelWindow {
            id: layer
            required property int modelData
            readonly property bool leftSide: desktop.usesLeft && modelData === 0
            readonly property bool rightSide: desktop.usesRight && (!desktop.split || modelData === 1)

            screen: desktop.modelData || null
            visible: desktop.fullDesktop || leftSide || rightSide
            anchors {
                left: desktop.fullDesktop || layer.leftSide
                right: desktop.fullDesktop || layer.rightSide
                top: desktop.fullDesktop || topLeft.items.length > 0 || topRight.items.length > 0
                bottom: desktop.fullDesktop || bottomLeft.items.length > 0 || bottomRight.items.length > 0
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
            exclusionMode: desktop.fullDesktop ? ExclusionMode.Ignore : ExclusionMode.Normal
            focusable: false
            color: "transparent"
            mask: desktop.interactive ? null : emptyInput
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

            Item {
                anchors.fill: parent
                anchors.leftMargin: desktop.fullDesktop ? 16 : 0
                anchors.rightMargin: desktop.fullDesktop ? 16 : 0
                anchors.topMargin: desktop.fullDesktop ? desktop.topInset : 0
                anchors.bottomMargin: desktop.fullDesktop ? desktop.bottomInset : 0
                CornerGrid { id: topLeft; anchors.top: parent.top; anchors.left: parent.left; corner: 0; populated: layer.leftSide }
                CornerGrid { id: topRight; anchors.top: parent.top; anchors.right: parent.right; corner: 1; populated: layer.rightSide }
                CornerGrid { id: bottomLeft; anchors.bottom: parent.bottom; anchors.left: parent.left; corner: 2; populated: layer.leftSide }
                CornerGrid { id: bottomRight; anchors.bottom: parent.bottom; anchors.right: parent.right; corner: 3; populated: layer.rightSide }
            }
        }
    }
}
