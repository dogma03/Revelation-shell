pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

QtObject {
    id: service
    readonly property bool enabled: !!Quickshell.env("MANGO_INSTANCE_SIGNATURE")
    property bool overview: false
    readonly property bool watching: enabled && WidgetPrefs.settingsLoaded && !WidgetPrefs.sessionLocked
        && (overview || WidgetPrefs.enabled("tags")
            || (!WidgetPrefs.minimalBar && !WidgetPrefs.presenting && WidgetPrefs.moduleAssigned("tags")))
    property var outputs: []
    onWatchingChanged: if (!watching) outputs = []
    readonly property Process stream: Process {
        command: [Quickshell.shellPath("kiroshi-tags")]
        running: service.watching
        stdout: SplitParser {
            onRead: line => { if (service.watching) service.outputs = JSON.parse(line) }
        }
    }
    function forOutput(name) {
        return outputs.find(output => output.name === name)?.tags || []
    }
}
