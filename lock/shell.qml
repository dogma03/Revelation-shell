pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Services.Pam

ShellRoot {
    id: app
    property bool awake: false
    property bool prompting: false
    property bool retry: false
    property string status: WidgetPrefs.label("Ожидание запроса входа…", "Waiting for login prompt…")
    function begin() {
        if (!lock.secure || pam.active) return
        retry = false
        prompting = false
        status = WidgetPrefs.label("Проверка…", "Checking…")
        if (!pam.start()) {
            retry = true
            status = WidgetPrefs.label("Не удалось начать проверку. Повторить?", "Could not start authentication. Retry?")
        }
    }
    IpcHandler {
        target: "sessionLock"
        function secure(): bool { return lock.secure }
        // A lid close can interrupt an already open password prompt. Return
        // every display to the saver without releasing the Wayland lock.
        function showSaver(): bool {
            if (!lock.secure) return false
            app.awake = false
            app.prompting = false
            app.retry = false
            if (pam.active) pam.abort()
            return true
        }
    }
    PamContext {
        id: pam
        config: "hyprlock"
        onPamMessage: {
            app.prompting = responseRequired
            app.status = message
        }
        onCompleted: result => {
            app.prompting = false
            if (!app.awake) return
            if (result === PamResult.Success && lock.secure) {
                Quickshell.execDetached(["qs","-c","kiroshi","ipc","call","kiroshiTools","lockChanged","false"])
                lock.locked = false
                Qt.quit()
            } else {
                app.status = result === PamResult.Failed ? WidgetPrefs.label("Ответ не принят", "Response rejected") : WidgetPrefs.label("Проверка не завершена", "Authentication incomplete")
                app.retry = true
            }
        }
    }
    WlSessionLock {
        id: lock
        Component.onCompleted: locked = true
        onSecureStateChanged: if (secure) {
            Quickshell.execDetached(["qs","-c","kiroshi","ipc","call","kiroshiTools","lockChanged","true"])
            if (app.awake) app.begin()
        }
        WlSessionLockSurface {
            color: "#0c100f"
            LockFace {
                anchors.fill: parent
                awake: app.awake
                onWakeRequested: {
                    if (app.awake) return
                    app.awake = true
                    app.begin()
                }
                accepting: lock.secure && app.prompting
                retryAvailable: app.retry
                prompt: app.status
                onRetryRequested: app.begin()
                onSubmitted: answer => {
                    if (!lock.secure || !pam.responseRequired || !app.prompting) return
                    app.prompting = false
                    app.status = WidgetPrefs.label("Проверка…", "Checking…")
                    pam.respond(answer)
                }
            }
        }
    }
}
