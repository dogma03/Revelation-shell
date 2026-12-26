pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland

PanelWindow {
    id: tool
    required property string mode
    signal dismissed()
    readonly property bool editing: mode === "edit"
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
    mask: interactive ? null : pinned ? pinRegion : empty
    Region { id: empty }
    Region { id: pinRegion; item: scan.item as Item }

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
                    if (data.image) {
                        tool.waiting = false
                        tool.message = ""
                        tool.frame = data
                        if (!tool.output) tool.finish()
                    } else tool.feedback(data)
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
        Keys.onReleased: event => {
            if (tool.mode === "hold" && !event.isAutoRepeat
                && [Qt.Key_Z, Qt.Key_Meta, Qt.Key_Shift, Qt.Key_Super_L, Qt.Key_Super_R].includes(event.key))
                tool.finish()
        }
        MouseArea {
            anchors.fill: parent
            enabled: !tool.magnify && !tool.pinned && !tool.editing
            onClicked: tool.finish()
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
