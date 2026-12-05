pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

// Обои: список файлов, текущая картинка, установка через hyprpaper.
// Скрипты — scripts/wallpaper-set.sh и scripts/wallpaper-restore.sh.
QtObject {
    id: root

    property string current: ""
    property var files: []
    property bool ready: false

    function refresh() {
        if (lister.running)
            lister.write("refresh\n")
        else
            lister.running = true
    }

    // перечитать сохранённый путь (например, если обои сменили извне)
    function refreshCurrent() {
        if (!reader.running)
            reader.running = true
    }

    readonly property FileView presetFile: FileView {
        path: (Quickshell.env("XDG_STATE_HOME") || (Quickshell.env("HOME") + "/.local/state")) + "/kiroshi/wallpaper-preset"
        printErrors: false
        watchChanges: true
        onFileChanged: reload()
        onLoaded: root.savedPreset = text().trim() || "Auto"
    }
    property string savedPreset: "Auto"
    property var filterSettings: ["none", "45"]
    readonly property FileView filterFile: FileView {
        path: (Quickshell.env("XDG_STATE_HOME") || (Quickshell.env("HOME") + "/.local/state")) + "/kiroshi/wallpaper-filter"
        printErrors: false
        watchChanges: true
        onFileChanged: reload()
        onLoaded: {
            const fields = text().trim().split(/\s+/)
            if (fields.length >= 2) root.filterSettings = fields.slice(0, 2)
        }
    }
    function setWallpaper(path, preset, effect, strength) {
        if (!path)
            return
        const filter = effect ? [effect, String(strength)] : []
        enqueue(["bash", Quickshell.shellPath("scripts/wallpaper-set.sh"), path, preset || ""].concat(filter))
    }

    function setPalette(preset) {
        enqueue(["bash", Quickshell.shellPath("scripts/apply-palette.sh"), preset])
    }

    property var pendingCommand: null
    property string failure: ""
    function enqueue(command) {
        pendingCommand = command
        applyPending()
    }
    function applyPending() {
        if (!pendingCommand || restorer.running || setter.running)
            return
        failure = ""
        const command = pendingCommand
        pendingCommand = null
        setter.exec(command)
    }

    function random() {
        if (files.length === 0)
            return
        let pick = files[Math.floor(Math.random() * files.length)]
        if (files.length > 1 && pick === current)
            pick = files[(files.indexOf(pick) + 1) % files.length]
        setWallpaper(pick)
    }

    function baseName(path) {
        const parts = path.split("/")
        return parts[parts.length - 1]
    }

    function fileUrl(path) {
        return "file://" + path.split("/").map(encodeURIComponent).join("/")
    }

    // восстановление при старте: сохранённые обои или случайные в первый раз
    readonly property Process restorer: Process {
        command: ["bash", Quickshell.shellPath("scripts/wallpaper-restore.sh")]
        running: true
        onExited: code => {
            if (code === 0) Theme.wal.colors.reload()
            Qt.callLater(root.applyPending)
        }
        stdout: SplitParser {
            onRead: line => {
                const path = line.trim()
                if (path !== "")
                    root.current = path
            }
        }
    }

    readonly property Process lister: Process {
        command: [Quickshell.shellPath("kiroshi-wallpaper-list"), Quickshell.env("HOME") + "/Wallpapers"]
        stdinEnabled: true
        stdout: SplitParser {
            onRead: line => {
                root.files = JSON.parse(line)
                root.ready = true
            }
        }
    }

    readonly property Process reader: Process {
        command: ["bash", "-c",
            "cat \"${XDG_STATE_HOME:-$HOME/.local/state}/kiroshi/wallpaper\" 2>/dev/null"]
        stdout: StdioCollector {
            onStreamFinished: {
                const path = text.trim()
                if (path !== "" && !root.current)
                    root.current = path
            }
        }
    }

    readonly property Process setter: Process {
        stdout: SplitParser { onRead: path => { if (path) root.current = path } }
        onExited: code => {
            if (code === 0) Theme.wal.colors.reload()
            else
                root.failure = "Не удалось применить обои и палитру pywal"
            Qt.callLater(root.applyPending)
        }
    }

    Component.onCompleted: {
        refresh()
        refreshCurrent()
    }
}
