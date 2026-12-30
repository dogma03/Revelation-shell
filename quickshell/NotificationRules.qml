import QtQuick
import Quickshell
import Quickshell.Io

QtObject {
    id: rules
    property string error: ""
    readonly property FileView store: FileView {
        path: (Quickshell.env("XDG_STATE_HOME") || Quickshell.env("HOME") + "/.local/state")
              + "/kiroshi/notification-rules.json"
        watchChanges: true
        onFileChanged: reload()
        onLoaded: rules.modes = rules.readModes()
        preload: false
        blockAllReads: true
        atomicWrites: true
        blockWrites: true
        printErrors: false
        onSaveFailed: rules.error = WidgetPrefs.label("Не удалось сохранить режим уведомлений", "Could not save notification mode")
        onSaved: rules.error = ""
    }

    function readModes() {
        const raw = store.text()
        if (!raw) return {}
        try {
            const data = JSON.parse(raw)
            if (data && typeof data === "object" && !Array.isArray(data)) {
                // Battery notifications use the shell's display name as their key.
                const oldKey = "name:Kiroshi Shell"
                if (oldKey in data) {
                    const key = "name:Revelation Shell"
                    if (!(key in data)) data[key] = data[oldKey]
                    delete data[oldKey]
                }
                return data
            }
        } catch (e) {}
        return null
    }
    property var modes: readModes()

    function keyFor(n) {
        if (n.desktopEntry) return "desktop:" + n.desktopEntry
        return "name:" + (n.appName || "system")
    }
    function modeFor(key) {
        const value = modes?.[key]
        return value === "silent" || value === "history" ? value : "sound"
    }
    function setMode(key, mode) {
        if (!key || !["sound", "silent", "history"].includes(mode)) return
        if (modes === null) {
            error = WidgetPrefs.label("Не удалось прочитать файл режимов уведомлений", "Could not read notification rules")
            return
        }
        const next = Object.assign({}, modes)
        if (mode === "sound") delete next[key]
        else next[key] = mode
        error = ""
        store.setText(JSON.stringify(next, null, 2))
        if (!error) modes = next
    }
}
