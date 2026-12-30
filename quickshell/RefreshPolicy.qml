import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.UPower

QtObject {
    id: policy
    readonly property var plan: WidgetPrefs.refreshPlan
    readonly property bool maximum: WidgetPrefs.maximumSaving
    property bool lightRunning: false
    property bool holdingLights: false
    readonly property bool unplugged: !!plan && UPower.onBattery
    onUnpluggedChanged: if (plan) Sys.telemetry.sample()
    readonly property string source: maximum ? "maximum" : !plan ? "" : ["battery","ac"][Sys.telemetry.externalPower] || ""
    property bool managed: false
    property string failure: ""
    readonly property string request: !WidgetPrefs.settingsLoaded ? "" : maximum ? "maximum"
        : plan && source ? JSON.stringify(plan)+" "+source : (managed && !plan) || holdingLights ? "restore" : ""
    readonly property string displays: plan || maximum ? Quickshell.screens.map(s => s.name).join(",") : ""
    property bool pending: false
    function schedule() {
        pending = false
        if (request) delay.restart()
        else delay.stop()
    }
    onDisplaysChanged: if (plan || maximum) schedule()
    onRequestChanged: schedule()
    onLightRunningChanged: if (!lightRunning && pending) Qt.callLater(apply)
    // Recover a previous session change if the shell was stopped during a switch.
    readonly property FileView state: FileView {
        path: Quickshell.env("XDG_RUNTIME_DIR") ? Quickshell.env("XDG_RUNTIME_DIR")+"/revelation-maximum.json" : ""
        preload: false
        blockAllReads: true
        printErrors: false
    }
    Component.onCompleted: if (state.text()) holdingLights = true
    readonly property Timer delay: Timer {
        interval: policy.maximum || policy.holdingLights ? 220 : 800
        onTriggered: {
            policy.pending = true
            policy.apply()
        }
    }
    // Resume on worker completion, with the latest request. Never race the
    // original RGB colour restore or poll while an output switch is in flight.
    function apply() {
        if (!pending || !request || job.running || (maximum && lightRunning)) return
        pending = false
        managed = maximum || (!!plan && !!source)
        job.saving = maximum
        if (maximum) holdingLights = true
        job.exec(["python3","-I",Quickshell.shellPath("scripts/display-rate.py"),
            "apply",JSON.stringify(source && plan || null),source])
    }
    readonly property Process job: Process {
        property bool saving: false
        onExited: {
            if (!saving) policy.holdingLights = false
            if (policy.pending) Qt.callLater(policy.apply)
        }
        stdout: StdioCollector {
            onStreamFinished: {
                let status = "failed"
                try {
                    const data = JSON.parse(text)
                    status = data.status || data.error
                } catch(e) {}
                if (status === "ok") { policy.failure = ""; return }
                if (policy.failure === status) return
                policy.failure = status
                const message = status === "lights" ? WidgetPrefs.label(
                    "Не удалось изменить подсветку. Проверь brightnessctl и права доступа к устройству.",
                    "Could not adjust backlighting. Check brightnessctl and device permissions.") : WidgetPrefs.label(
                    "Не удалось изменить частоту. Проверь доступные режимы экрана в разделе «Питание».",
                    "Could not change refresh rate. Check display modes under Power.")
                Quickshell.execDetached(["notify-send","-a","Revelation Shell","--",message])
            }
        }
    }
}
