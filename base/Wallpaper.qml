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
    property var previews: null
    property bool ready: false

    property int previewStart: 0
    property int previewEnd: 0
    property int listRevision: 0

    function requestPreview() {
        if (!Ui.wallpaperOpen || !previews || thumbnail.running) return
        const end = Math.min(files.length, previewEnd)
        for (let i = previewStart; i < end; ++i) {
            const path = files[i]
            if (previews[path] !== undefined) continue
            thumbnail.path = path
            thumbnail.revision = listRevision
            thumbnail.exec([Quickshell.shellPath("kiroshi-wallpaper-list"), path, "--thumbnail"])
            return
        }
    }
    onPreviewStartChanged: Qt.callLater(requestPreview)
    onPreviewEndChanged: Qt.callLater(requestPreview)

    readonly property Process thumbnail: Process {
        property string path: ""
        property int revision: 0
        stdout: StdioCollector { id: thumbnailOutput }
        onExited: code => {
            if (revision === root.listRevision) {
                const preview = code === 0 ? JSON.parse(thumbnailOutput.text) : path
                root.previews = Object.assign({}, root.previews, { [path]: preview })
            }
            Qt.callLater(root.requestPreview)
        }
    }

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

    readonly property bool changingWallpaper: setter.running || restorer.running || pendingCommand !== null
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
        command: [Quickshell.shellPath("kiroshi-wallpaper-list"), Quickshell.env("HOME") + "/Wallpapers", "--cached-thumbnails"]
        stdinEnabled: true
        stdout: SplitParser {
            onRead: line => {
                const event = JSON.parse(line)
                root.listRevision++
                root.previews = event.previews || null
                root.files = event.files || event
                root.ready = true
                Qt.callLater(root.requestPreview)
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
