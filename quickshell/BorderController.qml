import QtQuick
import Quickshell
import Quickshell.Io

QtObject {
    id: borders
    readonly property bool enabled: !!Quickshell.env("MANGO_INSTANCE_SIGNATURE") && WidgetPrefs.customBorders
    readonly property color focusInk: WidgetPrefs.borderColor("borderActive") || Theme.accent
    readonly property color inactiveInk: WidgetPrefs.borderColor("borderInactive")
        || Theme.wal.blend(Theme.bg,Theme.accent,0.42)
    readonly property string style: enabled
        ? [WidgetPrefs.borderWidth, WidgetPrefs.borderOpacity, focusInk, inactiveInk].join("/") : ""
    property bool managed: false
    property bool failed: false
    property string previousWidth: ""
    // Coalesce slider changes. Never reload the compositor or rewrite the user's
    // config. The wallpaper helper continues to maintain the native palette.
    onStyleChanged: if (style || managed) delay.restart()
    readonly property Timer delay: Timer {
        interval: 180
        onTriggered: {
            if (borders.apply.running) { restart(); return }
            if (!borders.style && !borders.managed) return
            const args = borders.style.split("/")
            if (args[0] === borders.previousWidth) args[0] = "-"
            borders.previousWidth = String(WidgetPrefs.borderWidth)
            borders.managed = !!borders.style
            if (!borders.managed) borders.previousWidth = ""
            borders.apply.exec(["python3","-I",Quickshell.shellPath("scripts/mango-borders.py")]
                .concat(borders.managed ? ["--style",...args] : ["--restore"]))
        }
    }
    readonly property Process apply: Process {
        onExited: code => {
            borders.failed = code !== 0
            if (code) {
                borders.previousWidth = ""
                console.warn("Revelation: Mango border update failed")
            }
        }
    }
}
