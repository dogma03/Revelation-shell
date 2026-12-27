import QtQuick
import Quickshell
import "WindowOps.js" as Ops

QtObject {
    id: router
    required property var feed
    required property bool restoring
    readonly property bool routing: WidgetPrefs.windowRules.length > 0
    readonly property bool pausing: WidgetPrefs.pauseCovered || WidgetPrefs.asciiMusic || WidgetPrefs.asciiClock
    readonly property bool watching: routing || pausing
    readonly property bool usable: feed.ready && !feed.failed
    property var seen: null

    function update() {
        if (!routing || !usable || restoring) {
            seen = null
            return
        }
        const result = Ops.route(seen, feed.clients, WidgetPrefs.windowRules, Quickshell.screens.map(s => s.name))
        seen = result.seen
        for (const command of result.commands) Quickshell.execDetached(command)
    }
    onUsableChanged: update()
    onRoutingChanged: update()
    onRestoringChanged: update()
    readonly property Connections windowEvents: Connections {
        target: router.feed
        function onClientsChanged() { router.update() }
    }

    readonly property var hidden: !pausing || !usable ? [] : Quickshell.screens
        .filter(s => Ops.covered(s,feed.clients,
            Theme.barPosition === "top" ? Theme.barHeight : 0,
            Theme.barPosition === "bottom" ? Theme.barHeight : 0))
        .map(s => s.name)
    // Restore immediately, but avoid unloading widgets in the middle of a drag.
    property var occluded: []
    readonly property var paused: WidgetPrefs.pauseCovered ? occluded : []
    onPausedChanged: WidgetPrefs.coveredOutputs = paused
    onOccludedChanged: WidgetPrefs.coveredWallpapers = occluded
    onHiddenChanged: {
        const active = occluded.filter(name => hidden.includes(name))
        if (active.length !== occluded.length) occluded = active
        if (hidden.length === active.length) delay.stop()
        else if (!delay.running) delay.start()
    }
    readonly property Timer delay: Timer {
        interval: 300
        onTriggered: router.occluded = router.hidden
    }
    Component.onDestruction: {
        WidgetPrefs.coveredOutputs = []
        WidgetPrefs.coveredWallpapers = []
    }
}
