import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland

QtObject {
    id: typing
    required property bool blocked
    readonly property bool enabled: WidgetPrefs.rememberLayout && KbLayout.mango
    // Store app IDs only for this shell session. Never keep window titles or input.
    property var choices: new Map()
    property string pending: ""
    property string current: {
        if (!enabled || blocked) return ""
        const t = ToplevelManager.activeToplevel
        return t?.activated && t.appId ? t.appId.slice(0,192) : ""
    }
    readonly property string code: enabled && !correction.running ? KbLayout.activeCode : ""
    onEnabledChanged: if (!enabled) {
        choices.clear()
        pending = ""
        release.stop()
    }
    onCurrentChanged: settle.restart()
    onCodeChanged: {
        if (!["US","RU"].includes(code)) return
        if (pending) {
            if (code === pending) {
                pending = ""
                release.stop()
                settle.restart()
            }
            return
        }
        if (current && !settle.running) choices.set(current,code)
    }
    function restore() {
        if (!current || pending || !["US","RU"].includes(code)) return
        const wanted = choices.get(current)
        if (!wanted) {
            if (choices.size >= 256) choices.delete(choices.keys().next().value)
            choices.set(current,code)
        } else if (wanted !== code) {
            pending = wanted
            release.restart()
            KbLayout.next()
        }
    }
    readonly property Timer settle: Timer { interval: 95; onTriggered: typing.restore() }
    readonly property Timer release: Timer {
        interval: 1000
        onTriggered: typing.pending = ""
    }

    function correct() {
        if (blocked) return "private"
        if (!KbLayout.mango) return "no-mango"
        if (correction.running) return "busy"
        correction.running = true
        return "ok"
    }
    onBlockedChanged: if (blocked && correction.running) correction.running = false
    readonly property Process correction: Process {
        command: ["python3","-I",Quickshell.shellPath("scripts/layout-fix.py")]
        stdout: StdioCollector {
            onStreamFinished: {
                const status = text.trim()
                if (status === "ok" || typing.blocked) return
                const messages = {
                    copied: WidgetPrefs.label("Исправленный текст в буфере обмена","Corrected text copied to clipboard"),
                    empty: WidgetPrefs.label("Выдели текст в приложении с поддержкой PRIMARY","Select text in an app that supports PRIMARY"),
                    unchanged: WidgetPrefs.label("В выделении нет букв RU или US","No Russian or English letters selected"),
                    focus: WidgetPrefs.label("Активное окно изменилось","Active window changed")
                }
                Quickshell.execDetached(["notify-send","-a","Revelation Shell","--",
                    messages[status] || WidgetPrefs.label("Не удалось исправить раскладку","Could not correct the layout")])
            }
        }
    }
}
