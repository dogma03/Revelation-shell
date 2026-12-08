import QtQuick

Translate {
    id: motion
    required property Component requestedPanel
    required property var requestedScreen
    property Component shownPanel: null
    property var shownScreen: null
    property real progress: 0
    y: (Theme.barPosition === "top" ? -6 : 6) * (1 - progress)

    function sync() {
        const opening = requestedPanel !== null && !!requestedScreen
        if (!opening && !shownPanel) return
        slide.stop()
        if (opening) {
            if (shownPanel !== requestedPanel || shownScreen !== requestedScreen)
                progress = 0
            shownScreen = requestedScreen
            shownPanel = requestedPanel
        }
        const end = opening ? 1 : 0
        if (WidgetPrefs.savingPower || progress === end) {
            progress = end
            if (!opening) releasePanel()
            return
        }
        slide.to = end
        slide.duration = Math.max(1, Math.round(120 * Math.abs(end - progress)))
        slide.easing.type = opening ? Easing.OutCubic : Easing.InCubic
        slide.start()
    }

    function releasePanel() {
        shownPanel = null
        shownScreen = null
    }

    readonly property NumberAnimation slide: NumberAnimation {
        target: motion
        property: "progress"
        onFinished: if (to === 0 && !(motion.requestedPanel && motion.requestedScreen))
                        motion.releasePanel()
    }

    // Resolve the panel and its output together after Ui finishes switching.
    onRequestedPanelChanged: Qt.callLater(sync)
    onRequestedScreenChanged: Qt.callLater(sync)
    Component.onCompleted: Qt.callLater(sync)
}
