pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import "WindowOps.js" as Ops

PanelWindow {
    id: probe
    required property var modelData
    required property var feed
    signal dismissed()
    screen: modelData
    anchors { left: true; right: true; top: true; bottom: true }
    exclusionMode: ExclusionMode.Ignore
    color: "transparent"
    visible: !WidgetPrefs.presenting
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "kiroshi-inspect"
    WlrLayershell.keyboardFocus: screen === Quickshell.screens[0] ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None
    focusable: screen === Quickshell.screens[0]

    readonly property var client: pointer.containsMouse ? Ops.under(feed.clients,screen.name,
        screen.x+pointer.mouseX, screen.y+pointer.mouseY) : null
    readonly property int selected: client?.id ?? -1
    property var sample: null
    onSelectedChanged: {
        sample = null
        if (selected >= 0) delay.restart()
    }
    function read() {
        if (!client || !worker.startedOk || worker.busy) return
        worker.busy = true
        worker.write(selected + " " + client.pid + "\n")
    }
    Timer { id: delay; interval: 85; onTriggered: probe.read() }
    Timer { interval: 1000; repeat: true; running: probe.selected >= 0; onTriggered: probe.read() }
    Process {
        id: worker
        property bool startedOk: false
        property bool busy: false
        stdinEnabled: true
        command: ["python3","-I",Quickshell.shellPath("scripts/window-stats.py")]
        running: pointer.containsMouse
        onStarted: { startedOk = true; probe.read() }
        onExited: { startedOk = false; busy = false }
        stdout: SplitParser {
            onRead: line => {
                worker.busy = false
                try {
                    const data = JSON.parse(line)
                    if (probe.selected === data.id) probe.sample = data
                    else delay.restart()
                } catch (e) { probe.sample = null }
            }
        }
    }

    MouseArea {
        id: pointer
        anchors.fill: parent
        hoverEnabled: true
        acceptedButtons: Qt.AllButtons
        cursorShape: Qt.CrossCursor
        focus: true
        Keys.onEscapePressed: probe.dismissed()
        onClicked: probe.dismissed()
    }
    Rectangle {
        visible: !!probe.client
        x: (probe.client?.x || 0)-probe.screen.x
        y: (probe.client?.y || 0)-probe.screen.y
        width: probe.client?.w || 0
        height: probe.client?.h || 0
        color: Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.055)
        border.width: 2
        border.color: Theme.accent
    }
    component Caption: Text {
        width: 296
        color: Theme.fg
        elide: Text.ElideRight
        font.family: Theme.mono
        font.pixelSize: 13
        textFormat: Text.PlainText
    }
    Rectangle {
        visible: pointer.containsMouse
        x: Math.max(0, Math.min(pointer.mouseX+24,probe.width-width-8))
        y: Math.max(0, pointer.mouseY+height+32>probe.height ? pointer.mouseY-height-20 : pointer.mouseY+20)
        width: 322
        height: readings.implicitHeight+24
        color: Theme.surface
        border.color: Theme.accent
        Column {
            id: readings
            x: 13; y: 12; spacing: 6
            Caption {
                text: probe.feed.failed ? WidgetPrefs.label("Нет связи с MangoWM","MangoWM unavailable")
                    : probe.client ? "[ " + (probe.client.app || String(probe.client.id)) + " ]"
                    : WidgetPrefs.label("Наведи указатель на окно","Point at a window")
                color: Theme.accent
                font.bold: true
            }
            Caption {
                visible: !!probe.client
                text: !probe.sample ? "…" : probe.sample.unavailable
                    ? WidgetPrefs.label("Нет данных процесса", "Process data unavailable")
                    : "PID " + probe.sample.pid + WidgetPrefs.label("    ЦП ", "    CPU ")
                        + (probe.sample.cpu === null ? "…" : probe.sample.cpu.toFixed(1)+"%")
            }
            Caption {
                visible: !!probe.sample && !probe.sample.unavailable
                readonly property int seconds: probe.sample?.seconds || 0
                text: "RSS " + (probe.sample?.memory ?? 0) + WidgetPrefs.label(" МиБ"," MiB")
                    + "   " + Math.floor(seconds/3600) + ":" + String(Math.floor(seconds/60)%60).padStart(2,"0")
                    + ":" + String(seconds%60).padStart(2,"0")
            }
            Caption { color: Theme.muted; text: WidgetPrefs.label("Клик или Esc · выход", "Click or Esc · exit") }
        }
    }
}
