import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.UPower

QtObject {
    id: policy
    readonly property var plan: WidgetPrefs.refreshPlan
    readonly property bool unplugged: !!plan && UPower.onBattery
    onUnpluggedChanged: if (plan) Sys.telemetry.sample()
    readonly property string source: !plan ? "" : ["battery","ac"][Sys.telemetry.externalPower] || ""
    property bool managed: false
    property string failure: ""
    readonly property string request: !WidgetPrefs.settingsLoaded ? "" : plan
        ? source && JSON.stringify(plan)+" "+source : managed ? "restore" : ""
    readonly property string displays: plan ? Quickshell.screens.map(s => s.name).join(",") : ""
    onDisplaysChanged: if (plan) retry.restart()
    onRequestChanged: if (request) retry.restart()
    readonly property Timer retry: Timer {
        interval: 800
        onTriggered: {
            if (policy.job.running) { restart(); return }
            if (!policy.request) return
            policy.managed = !!policy.plan
            policy.job.exec(["python3","-I",Quickshell.shellPath("scripts/display-rate.py"),
                "apply",JSON.stringify(policy.plan || null),policy.source])
        }
    }
    readonly property Process job: Process {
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
                Quickshell.execDetached(["notify-send","-a","Revelation Shell","--",WidgetPrefs.label(
                    "Не удалось изменить частоту. Проверь доступные режимы экрана в разделе «Питание».",
                    "Could not change refresh rate. Check display modes under Power.")])
            }
        }
    }
}
