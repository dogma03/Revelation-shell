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
        if (!lister.running)
            lister.running = true
    }

    // перечитать сохранённый путь (например, если обои сменили извне)
    function refreshCurrent() {
        if (!reader.running)
            reader.running = true
    }

    function setWallpaper(path) {
        if (path === "" || setter.running)
            return
        setter.command = ["bash", Quickshell.shellPath("scripts/wallpaper-set.sh"), path]
        setter.running = true
        root.current = path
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
        stdout: SplitParser {
            onRead: line => {
                const path = line.trim()
                if (path !== "")
                    root.current = path
            }
        }
    }

    // список картинок в ~/Wallpapers (до двух уровней вложенности)
    readonly property Process lister: Process {
        command: ["bash", "-c",
            "find \"$HOME/Wallpapers\" -maxdepth 2 -type f " +
            "\\( -iname '*.jpg' -o -iname '*.jpeg' -o -iname '*.png' -o -iname '*.webp' \\) " +
            "2>/dev/null | sort"]
        stdout: StdioCollector {
            onStreamFinished: {
                const out = text.trim()
                root.files = out === "" ? [] : out.split("\n")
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
                if (path !== "")
                    root.current = path
            }
        }
    }

    readonly property Process setter: Process {}

    Component.onCompleted: {
        refresh()
        refreshCurrent()
    }
}
