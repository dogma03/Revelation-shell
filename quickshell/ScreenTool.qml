pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland

PanelWindow {
    id: tool
    required property string mode
    signal dismissed()
    readonly property bool scrolling: mode === "scroll" && frame?.scroll === true
    readonly property bool editing: mode === "edit" || mode === "scroll" && !!frame?.image
    readonly property bool halted: ["changed","failed","limit"].includes(frame?.status)
    property bool finalizing: false
    readonly property bool magnify: mode === "lens" || mode === "hold"
    property var frame: null
    property string message: ""
    property bool failed: false
    property bool waiting: false
    property bool pinned: false
    property bool closing: false
    readonly property var output: {
        const list = Quickshell.screens
        if (!frame) return list[0] || null
        if (frame.output) return list.find(s => s.name === frame.output) || null
        const x = frame.x + frame.w/2, y = frame.y + frame.h/2
        return list.find(s => x >= s.x && x < s.x+s.width && y >= s.y && y < s.y+s.height) || list[0] || null
    }
    onOutputChanged: if (frame && !output) finish()
    visible: !!output && !closing && !WidgetPrefs.presenting && (!!frame || !!message)
    screen: output
    anchors { left: true; right: true; top: true; bottom: true }
    exclusionMode: ExclusionMode.Ignore
    color: "transparent"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "kiroshi-scanner"
    readonly property bool interactive: visible && !!frame && !pinned
    focusable: interactive
    WlrLayershell.keyboardFocus: interactive ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None
    mask: scrolling ? scrollRegion : interactive ? null : pinned ? pinRegion : empty
    Region { id: empty }
    Region { id: pinRegion; item: scan.item as Item }
    Region { id: scrollRegion; item: strip.item as Item }

    function finish() {
        if (closing) return
        closing = true
        if (worker.running) worker.running = false
        dismissed()
    }
    function request(action) {
        if (waiting || pinned || !worker.running) return
        failed = false
        message = WidgetPrefs.label("Обработка…", "Working…")
        waiting = true
        worker.write(action + "\n")
    }
    // Only the small strip accepts mouse events. The page below still gets
    // wheel and touchpad scrolling. At most one frame is ever in flight.
    function stepScroll(done, lastFrame = true) {
        if (closing || !scrolling || finalizing || !worker.running || !strip.item) return
        if (!done && (waiting || halted)) return
        if (done) finalizing = true
        waiting = true
        const command = halted || !lastFrame ? "done" : (done ? "finish " : "next ") + strip.item.covered
        worker.write(command + "\n")
    }
    Timer {
        interval: 180
        running: tool.scrolling && tool.visible && !tool.waiting && !tool.finalizing && !tool.halted && !!strip.item
        onTriggered: tool.stepScroll(false)
    }
    Timer {
        id: idleLimit
        interval: 90000
        onTriggered: tool.stepScroll(true, false)
    }
    function feedback(value) {
        if (closing) return
        waiting = false
        failed = !!value.error
        const result = value.result
        const errors = {
            empty: WidgetPrefs.label("Ничего не распознано", "Nothing recognized"),
            language: WidgetPrefs.label("Нужны языки Tesseract rus или eng", "Tesseract needs rus or eng"),
            pixel: WidgetPrefs.label("Не удалось получить цвет · python-pillow", "Cannot sample color · python-pillow"),
            selection: WidgetPrefs.label("Выдели область побольше", "Select a larger area"),
            output: WidgetPrefs.label("Выдели область на одном экране", "Select a region on one display"),
            grim: WidgetPrefs.label("Не удалось снять область · grim", "Could not capture region · grim"),
            limit: WidgetPrefs.label("Достигнут предел в 80 правок", "Limit of 80 edits reached"),
            edit: WidgetPrefs.label("Не удалось применить правку или записать PNG", "Could not edit or write PNG"),
            fit: WidgetPrefs.label("Подпись не помещается в кадр", "Caption is too long for this image"),
            size: WidgetPrefs.label("Выдели меньшую область", "Select a smaller region")
        }
        message = failed ? errors[value.error] || WidgetPrefs.label("Не удалось выполнить · ", "Failed · ") + value.error
            : value.saved ? WidgetPrefs.label("Сохранено · ", "Saved · ") + value.saved
            : result === "image" ? WidgetPrefs.label("PNG скопирован", "PNG copied")
            : WidgetPrefs.label("Скопировано · ", "Copied · ") + (result === "text"
                ? WidgetPrefs.label("текст","text") : result === "qr" ? "QR" : result)
        if (!frame) toastDelay.restart()
    }

    Process {
        id: worker
        stdinEnabled: true
        command: ["python3", "-I", Quickshell.shellPath("scripts/screen-tools.py"),
                  tool.magnify ? "lens" : tool.mode, Theme.accent.toString(), Quickshell.screens[0]?.name || ""]
        Component.onCompleted: running = true
        stdout: SplitParser {
            onRead: line => {
                if (tool.closing) return
                try {
                    const data = JSON.parse(line)
                    if (data.scroll) {
                        if (!tool.scrolling) {
                            const screen = Quickshell.screens.find(s => data.x >= s.x && data.y >= s.y
                                && data.x+data.w <= s.x+s.width && data.y+data.h <= s.y+s.height)
                            if (!screen) {
                                tool.feedback({error:"output"})
                                worker.running = false
                                return
                            }
                        }
                        if (data.count !== tool.frame?.count) idleLimit.restart()
                        tool.frame = data
                        tool.waiting = tool.finalizing
                    } else if (data.image) {
                        const incomplete = tool.scrolling && ["overlap","back","changed","failed","limit"].includes(data.lastStatus)
                        idleLimit.stop()
                        tool.waiting = false
                        tool.failed = incomplete
                        tool.message = incomplete ? WidgetPrefs.label("Показана последняя успешно склеенная часть.", "Showing the last successfully stitched portion.") : ""
                        tool.frame = data
                        if (!tool.output) tool.finish()
                    } else {
                        if (tool.scrolling && data.error) tool.frame = null
                        tool.feedback(data)
                    }
                } catch (err) { tool.feedback({error:"capture"}) }
            }
        }
        onExited: code => {
            if (tool.closing) return
            if (!tool.frame && code && !tool.message) tool.feedback({error:"capture"})
            else if (tool.frame || !tool.message) tool.finish()
        }
    }
    Timer { id: toastDelay; interval: 2600; onTriggered: tool.finish() }
    Timer {
        running: tool.magnify
        interval: tool.mode === "hold" ? 30000 : 120000
        onTriggered: tool.finish()
    }
    Item {
        anchors.fill: parent
        focus: true
        Keys.onEscapePressed: tool.finish()
        Keys.onReturnPressed: if (tool.scrolling) tool.stepScroll(true)
        Keys.onEnterPressed: if (tool.scrolling) tool.stepScroll(true)
        Keys.onReleased: event => {
            if (tool.mode === "hold" && !event.isAutoRepeat
                && [Qt.Key_Z, Qt.Key_Meta, Qt.Key_Shift, Qt.Key_Super_L, Qt.Key_Super_R].includes(event.key))
                tool.finish()
        }
        MouseArea {
            anchors.fill: parent
            enabled: !tool.magnify && !tool.pinned && !tool.editing && !tool.scrolling
            onClicked: tool.finish()
        }
        Loader {
            id: strip
            active: tool.scrolling
            sourceComponent: ScrollStrip { controller: tool }
        }
        Loader {
            id: scan
            active: !!tool.frame && tool.mode === "scan"
            sourceComponent: ScannerCard { controller: tool }
        }
        Loader {
            anchors.fill: parent
            focus: active
            active: !!tool.frame && tool.editing
            sourceComponent: ScreenshotEditor { controller: tool }
        }
        Loader {
            anchors.fill: parent
            active: !!tool.frame && tool.magnify
            sourceComponent: Lens { controller: tool }
        }
        Rectangle {
            visible: !tool.frame && !!tool.message
            anchors.horizontalCenter: parent.horizontalCenter
            y: Theme.barHeight + 18
            width: result.implicitWidth + 32
            height: 40
            color: Theme.surface
            border.color: tool.failed ? Theme.warn : Theme.accent
            Text {
                id: result
                anchors.centerIn: parent
                textFormat: Text.PlainText
                font.family: Theme.mono
                font.pixelSize: 13
                text: tool.message
                color: Theme.fg
            }
        }
    }
}
