pragma ComponentBehavior: Bound
import QtQuick
import Quickshell.Networking
import "WidgetArt.js" as Art

Loader {
    id: monitor
    required property string kind
    width: 228
    sourceComponent: ({processes: processes, activity: activity, topology: topology, latency: latency, ioMap: ioMap})[kind]

    component Caption: Text {
        textFormat: Text.PlainText
        color: Theme.fg
        font.family: Theme.mono
        font.pixelSize: 12
        elide: Text.ElideRight
    }

    Component {
        id: processes
        Column {
            spacing: 4
            Caption {
                visible: !Sys.telemetry.processes.length
                text: WidgetPrefs.label("Сбор данных…","Sampling…")
                color: Theme.muted
            }
            Repeater {
                // Keep row objects when the top five or their order changes.
                model: Sys.telemetry.processes.length
                Item {
                    id: task
                    required property int index
                    readonly property var values: Sys.telemetry.processes[index] || ["",-1,0]
                    width: 228
                    height: 20
                    Caption { width: 106; text: task.values[0] }
                    Caption {
                        anchors.right: memory.left
                        width: 57
                        horizontalAlignment: Text.AlignRight
                        text: task.values[1]<0 ? "—" : task.values[1].toFixed(1)+"%"
                        color: WidgetPrefs.processSort==="cpu" ? Theme.accent : Theme.fg
                    }
                    Caption {
                        id: memory
                        anchors.right: parent.right
                        width: 63
                        horizontalAlignment: Text.AlignRight
                        text: Math.round(task.values[2])
                        color: WidgetPrefs.processSort==="mem" ? Theme.accent : Theme.fg
                    }
                    Rectangle {
                        anchors.bottom: parent.bottom
                        width: 228; height: 2; color: Theme.line
                        Rectangle {
                            height: 2
                            readonly property int field: WidgetPrefs.processSort==="mem" ? 2 : 1
                            width: Math.max(0,Math.min(228,Math.round(228*task.values[field] /
                                Math.max(0.1,Sys.telemetry.processes[0]?.[field] || 0))))
                            color: Theme.accent
                        }
                    }
                }
            }
        }
    }
    Component {
        id: activity
        Column {
            id: usage
            readonly property var log: Sys.telemetry.history
            spacing: 4
            Caption {
                visible: !WidgetPrefs.activityTracking || !usage.log.apps.length
                width: 228
                wrapMode: Text.Wrap
                text: !WidgetPrefs.activityTracking
                    ? WidgetPrefs.label("Включи учёт времени в", "Enable activity tracking in") + "\nLife Vision Revelation Control"
                    : usage.log.ioError ? WidgetPrefs.label("Ошибка истории", "History unavailable")
                    : WidgetPrefs.label("Ожидание активности", "Waiting for activity")
            }
            Repeater {
                model: Math.min(4,usage.log.apps.length)
                Item {
                    id: entry
                    required property int index
                    readonly property var values: usage.log.apps[index] || ["",0]
                    width: 228
                    height: 20
                    Caption {
                        width: 222-timeLabel.width
                        text: entry.values[0]
                    }
                    Caption {
                        id: timeLabel
                        anchors.right: parent.right
                        text: usage.log.duration(entry.values[1])
                        color: Theme.accent
                    }
                    Rectangle {
                        anchors.bottom: parent.bottom
                        height: 2
                        width: parent.width
                        color: Theme.line
                        Rectangle {
                            height: parent.height
                            width: Math.max(1,parent.width*entry.values[1]/Math.max(1,usage.log.apps[0]?.[1] || 1))
                            color: Theme.accent
                        }
                    }
                }
            }
        }
    }
    Component {
        id: topology
        Column {
            id: net
            spacing: 2
            readonly property var route: WidgetFeeds.sample.route
            readonly property string status: {
                if (!route) return WidgetPrefs.label("нет маршрута","no route")
                switch (Networking.connectivity) {
                case NetworkConnectivity.Full: return WidgetPrefs.label("в сети","online")
                case NetworkConnectivity.Limited: return WidgetPrefs.label("ограничен","limited")
                case NetworkConnectivity.Portal: return WidgetPrefs.label("нужен вход","sign in")
                case NetworkConnectivity.None: return WidgetPrefs.label("нет связи","offline")
                default: return WidgetPrefs.label("неизвестно","unknown")
                }
            }
            component Hop: Caption {
                width: 228
                font.family: WidgetPrefs.asciiFont
                color: WidgetPrefs.asciiColor || Theme.accent
            }
            Hop { text: WidgetPrefs.label("[ПК]  ","[PC]  ") + (net.route?.[0] || "—") }
            Hop { text: net.route ? " └──┐" : " ·  ×"; color: Theme.muted }
            Hop { text: WidgetPrefs.label("   [ШЛЮЗ] ","   [GW] ") + (net.route ? net.route[1] || WidgetPrefs.label("прямой","direct") : "—") }
            Hop { text: net.route ? "    └──┐" : "    ·  ×"; color: Theme.muted }
            Hop { text: WidgetPrefs.label("      [СЕТЬ] ","      [NET] ") + net.status }
        }
    }
    Component {
        id: latency
        Column {
            id: echo
            spacing: 5
            readonly property var values: WidgetFeeds.pings
            readonly property int count: values.length
            readonly property real maxMs: Math.max(50,...values)
            readonly property real latest: count ? values[count-1] : -1
            Caption {
                width: 228
                color: Theme.accent
                wrapMode: WidgetPrefs.pingEnabled ? Text.NoWrap : Text.Wrap
                text: !WidgetPrefs.pingEnabled ? WidgetPrefs.label("Включи пинг в", "Enable ping in") + "\nLife Vision Revelation Control"
                    : WidgetFeeds.pingError ? WidgetPrefs.label("Проверь сеть и ping", "Check network and ping")
                    : WidgetPrefs.pingHost + "  " + (!echo.count ? "…" : echo.latest < 0
                        ? WidgetPrefs.label("нет ответа","no reply")
                        : echo.latest.toFixed(1) + WidgetPrefs.label(" мс"," ms"))
            }
            Row {
                visible: WidgetPrefs.pingEnabled
                spacing: 1.5
                Repeater {
                    model: 30
                    Item {
                        id: sample
                        required property int index
                        readonly property var ms: echo.values[echo.count-30+index]
                        width: 6
                        height: 48
                        Rectangle {
                            anchors.bottom: parent.bottom
                            width: parent.width
                            height: sample.ms === undefined ? 2 : sample.ms < 0 ? 6
                                : Math.max(3,Math.round(48*sample.ms/echo.maxMs))
                            color: sample.ms === undefined ? Theme.line : sample.ms < 0 ? Theme.warn : Theme.accent
                        }
                    }
                }
            }
            Caption {
                visible: echo.count > 0
                width: 228
                text: WidgetPrefs.label("Потери ", "Loss ")
                    + Math.round(100*echo.values.filter(t => t<0).length/Math.max(1,echo.count))
                    + "%  /  " + echo.count + WidgetPrefs.label(" пак.", " packets")
            }
        }
    }
    Component {
        id: ioMap
        Column {
            spacing: 5
            Canvas {
                id: chart
                width: 228
                height: 68
                readonly property var readings: WidgetFeeds.disks
                readonly property color readInk: Theme.accent
                readonly property color writeInk: Theme.warn
                readonly property color emptyInk: Theme.line
                onReadingsChanged: requestPaint()
                onReadInkChanged: requestPaint()
                onWriteInkChanged: requestPaint()
                onEmptyInkChanged: requestPaint()
                onPaint: {
                    const ctx = getContext("2d")
                    ctx.clearRect(0,0,width,height)
                    for (let x = 0; x < 24; ++x) {
                        const pair = readings[readings.length-24+x]
                        const left = Math.floor(x*9.5)
                        for (let side = 0; side < 2; ++side) {
                            const load = Math.min(4,Math.log2(1+(pair?.[side] || 0)/512)/4)
                            const ink = side ? writeInk : readInk
                            for (let y = 0; y < 4; ++y) {
                                const amount = load - (side ? y : 3-y)
                                ctx.fillStyle = amount <= 0 ? emptyInk : amount >= 1 ? ink : Theme.wal.blend(emptyInk,ink,amount)
                                ctx.fillRect(left,y*8+side*36,8,7)
                            }
                        }
                    }
                }
            }
            Row {
                Repeater {
                    model: 2
                    Caption {
                        required property int index
                        width: 114
                        color: index ? Theme.warn : Theme.accent
                        text: (index ? WidgetPrefs.label("Зп ","W ") : WidgetPrefs.label("Чт ","R "))
                            + Art.rate(WidgetFeeds.sample.disk?.[index], WidgetPrefs.language)
                    }
                }
            }
        }
    }
}
