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
    property string status: "Ожидание запроса входа…"
    function begin() {
        if (!lock.secure || pam.active) return
        retry = false
        prompting = false
        status = "Проверка…"
        if (!pam.start()) {
            retry = true
            status = "Не удалось начать проверку. Повторить?"
        }
    }
    IpcHandler {
        target: "sessionLock"
        function secure(): bool { return lock.secure }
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
            if (result === PamResult.Success && lock.secure) {
                lock.locked = false
                Qt.quit()
            } else {
                app.status = result === PamResult.Failed ? "Ответ не принят" : "Проверка не завершена"
                app.retry = true
            }
        }
    }
    WlSessionLock {
        id: lock
        Component.onCompleted: locked = true
        onSecureStateChanged: if (secure && app.awake) app.begin()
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
                    app.status = "Проверка…"
                    pam.respond(answer)
                }
            }
        }
    }
}
