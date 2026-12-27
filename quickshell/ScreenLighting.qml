import QtQuick
import Quickshell
import Quickshell.Io

// One worker and one connection per shell, even with multiple bars.
QtObject {
    id: light
    required property bool blocked
    required property string focusedOutput
    readonly property bool allowed: WidgetPrefs.keyboardLight && !blocked && !WidgetPrefs.ultraSaving
    readonly property bool followFocus: allowed && !WidgetPrefs.lightOutput && Quickshell.screens.length > 1
    readonly property var display: {
        if (!allowed) return null
        const screens = Quickshell.screens
        if (WidgetPrefs.lightOutput)
            return screens.find(s => s.name === WidgetPrefs.lightOutput) || null
        return screens.find(s => s.name === focusedOutput) || Ui.focusedScreen || screens[0] || null
    }
    readonly property string config: !allowed || !display?.name ? "" : JSON.stringify({
        output:display.name, width:Math.round(display.width),
        style:WidgetPrefs.lightStyle, tempo:WidgetPrefs.lightTempo, brightness:WidgetPrefs.lightBrightness,
        brighten:WidgetPrefs.lightBrighten, start:WidgetPrefs.lightServer, eco:WidgetPrefs.savingPower
    })
    property var reply: null
    property bool stopping: false
    property bool started: false
    property string submitted: ""
    property bool ready: false

    Component.onCompleted: { ready = true; sync() }
    onConfigChanged: if (ready) sync()

    function sync() {
        if (!config) {
            retry.stop()
            reply = null
            if (job.running && started && !stopping) {
                stopping = true
                job.write("stop\n")
                deadline.restart()
            }
        } else if (!job.running) {
            retry.stop()
            job.running = true
        } else if (started && !stopping && config !== submitted) {
            submitted = config
            reply = null
            job.write(config+"\n")
        }
    }

    function status(action) {
        if (!WidgetPrefs.keyboardLight) return '{"state":"off"}'
        if (blocked) return '{"state":"private"}'
        if (WidgetPrefs.ultraSaving) return '{"state":"power"}'
        if (!config) return '{"state":"display"}'
        if (action === "retry") {
            if (started && !stopping && job.running) job.write("retry\n")
            else sync()
        }
        return JSON.stringify(reply || {state:"starting",output:display.name})
    }

    readonly property Timer retry: Timer {
        interval: 10000
        onTriggered: if (light.config) light.sync()
    }
    readonly property Timer deadline: Timer {
        interval: 4500
        onTriggered: if (light.stopping && light.job.running) light.job.running = false
    }
    readonly property Process job: Process {
        command: ["python3","-I",Quickshell.shellPath("scripts/keyboard-light.py")]
        stdinEnabled: true
        onStarted: { light.started = true; light.sync() }
        stdout: SplitParser {
            onRead: line => {
                if (!light.allowed || light.stopping) return
                try {
                    const data = JSON.parse(line)
                    if (data.output === light.display?.name) light.reply = data
                } catch (error) { light.reply = {state:"error"} }
            }
        }
        onExited: {
            const planned = light.stopping
            light.deadline.stop()
            light.stopping = false
            light.submitted = ""
            light.started = false
            light.reply = null
            if (!light.config) return
            if (planned) Qt.callLater(light.sync)
            else {
                light.reply = {state:"error"}
                light.retry.restart()
            }
        }
    }
}
