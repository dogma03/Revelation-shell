pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

QtObject {
    id: service
    readonly property bool enabled: !!Quickshell.env("MANGO_INSTANCE_SIGNATURE")
    property var outputs: []
    readonly property Process stream: Process {
        command: [Quickshell.shellPath("kiroshi-tags")]
        running: service.enabled
        stdout: SplitParser {
            onRead: line => { service.outputs = JSON.parse(line) }
        }
    }
    function forOutput(name) {
        return outputs.find(output => output.name === name)?.tags || []
    }
}
