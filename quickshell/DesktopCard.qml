pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import "WidgetArt.js" as Art

Rectangle {
    id: card
    required property string kind
    required property string caption
    required property string output
    readonly property var stats: Sys.telemetry
    readonly property var sample: WidgetFeeds.sample
    readonly property color ink: Theme.accent
    width: 252
    implicitHeight: body.implicitHeight+18
    height: implicitHeight
    color: Qt.rgba(Theme.surface.r,Theme.surface.g,Theme.surface.b,WidgetPrefs.opacity)
    border.width: Theme.edgeWidth
    border.color: Theme.line
    radius: Math.max(4, Theme.radius)

    component Label: Text {
        color: Theme.fg
        font.family: Theme.mono
        font.pixelSize: 12
        textFormat: Text.PlainText
    }
    Column {
        id: body
        x: 12; y: 9
        spacing: 7
        Item {
            width: 228
            height: Math.max(title.implicitHeight, reading.implicitHeight)
            Label {
                id: title
                anchors.verticalCenter: parent.verticalCenter
                text: card.caption
                color: Theme.muted
                font.family: Theme.ui
                font.bold: true
            }
            Label {
                id: reading
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                color: card.ink
                font.bold: true
                text: card.kind==="cpu" ? "2 мин · "+card.stats.cpu+"%" :
                      card.kind==="ram" ? card.stats.mem+"%" : card.kind==="packets" ? "/с" : ""
            }
        }
        Loader {
            sourceComponent: ({cpu:cpu,ram:ram,packets:packets,radar:radar,heat:heat,disk:disk,
                tags:tags,moon:moon,music:music,events:events})[card.kind]
        }
    }
    Component {
        id: cpu
        Canvas {
            width: 228; height: 36
            readonly property var history: card.stats.cpuHistory
            readonly property color accent: card.ink
            onHistoryChanged: requestPaint()
            onAccentChanged: requestPaint()
            onPaint: {
                const ctx=getContext("2d")
                ctx.clearRect(0,0,width,height)
                ctx.fillStyle=Theme.line
                for(const f of [0,0.5,1]) ctx.fillRect(0,f*(height-1),width,1)
                if(!history?.length) return
                const end=history[history.length-1][0]
                ctx.beginPath()
                for(let i=0;i<history.length;i++){
                    const x=width-2-(end-history[i][0])/120000*(width-4), y=height-2-history[i][1]/100*(height-4)
                    if(!i) ctx.moveTo(x,y)
                    else ctx.lineTo(x,y)
                    if(i===history.length-1){ctx.fillStyle=accent;ctx.fillRect(x-1,y-1,3,3)}
                }
                ctx.strokeStyle=accent;ctx.lineWidth=2;ctx.stroke()
                ctx.lineTo(width-2,height)
                ctx.lineTo(width-2-(end-history[0][0])/120000*(width-4),height)
                ctx.closePath()
                ctx.fillStyle=Qt.rgba(accent.r,accent.g,accent.b,0.14)
                ctx.fill()
            }
        }
    }
    Component {
        id: ram
        Item {
            id: meter
            width: card.width - 2 * body.x
            height: 14
            readonly property int segments: 20
            readonly property int filled: Math.round(card.stats.mem * segments / 100)
            Repeater {
                model: meter.segments
                Rectangle {
                    required property int index
                    x: Math.round(index * meter.width / meter.segments)
                    width: Math.max(0, Math.round((index + 1) * meter.width / meter.segments) - x - 2)
                    height: 8
                    anchors.verticalCenter: parent.verticalCenter
                    color: index < meter.filled ? card.ink : "transparent"
                    border.color: card.ink
                    border.width: 1
                }
            }
        }
    }
    Component { id: packets; Row {
        Repeater {
            model: ["TCP","UDP₄","ICMP₄"]
            Column {
                required property string modelData
                required property int index
                width: 76
                Label { text: parent.modelData; color: Theme.muted; font.pixelSize: 10 }
                Label {
                    readonly property real rate: card.stats.outgoing[parent.index]
                    text: rate >= 0 ? rate.toFixed(1) : "—"
                    color: card.ink
                }
            }
        }
    } }
    Component { id: radar; Row {
        spacing: 10
        Label { color: card.ink; text: Art.radar(WidgetFeeds.traffic); font.pixelSize: 11; lineHeight: 0.85 }
        Label { anchors.verticalCenter: parent.verticalCenter; text: "↓ "+Art.rate(card.sample.net?.[0])+"\n↑ "+Art.rate(card.sample.net?.[1]) }
    } }
    Component { id: heat; Label {
        width: 228; wrapMode: Text.Wrap
        text: (card.sample.temps || []).map(row=>row[0]+" "+"░▒▓█"[Math.min(3,Math.max(0,Math.floor((row[1]-30)/16)))]+row[1]+"°").join("  ") || "Нет показаний датчиков"
    } }
    Component { id: disk; Column {
        Label { text: "R "+Art.strip(WidgetFeeds.disks.map(d=>d[0])); color: card.ink }
        Label { text: "W "+Art.strip(WidgetFeeds.disks.map(d=>d[1])); color: Theme.warn }
        Label { text: Art.rate(card.sample.disk?.[0])+"  /  "+Art.rate(card.sample.disk?.[1]) }
    } }
    Component { id: tags; Item {
        id: orbit
        width: 228; height: entries.length ? 96 : 20
        readonly property var entries: MangoTags.forOutput(card.output)
        Label { visible: !orbit.entries.length; text: "Нет тегов на этом выходе" }
        Repeater {
            model: orbit.entries
            Row {
                required property var modelData
                required property int index
                readonly property real angle: 2*Math.PI*index/orbit.entries.length - Math.PI/2
                x: orbit.width/2-width/2+Math.cos(angle)*78
                y: orbit.height/2-height/2+Math.sin(angle)*34
                spacing: 2
                Label { text: parent.modelData.id; color: parent.modelData.active?card.ink:Theme.muted; font.bold: parent.modelData.active }
                readonly property var apps: modelData.apps || []
                Repeater {
                    model: parent.apps.slice(0,2)
                    Item {
                        required property string modelData
                        width: 12; height: 14
                        Image { id: icon; anchors.fill: parent; source: Quickshell.iconPath(DesktopEntries.heuristicLookup(parent.modelData)?.icon || parent.modelData,true); fillMode: Image.PreserveAspectFit }
                        Label { visible: icon.status!==Image.Ready; text:"▪" }
                    }
                }
                Label {
                    visible: parent.apps.length > 2
                    text: "+" + (parent.apps.length - 2)
                    font.pixelSize: 9
                }
            }
        }
    } }
    Component { id: moon; Row {
        id: lunar
        SystemClock { id: clock; precision: SystemClock.Hours }
        readonly property var phase: Art.moon(clock.date)
        spacing: 8
        Label { color: card.ink; text:lunar.phase.art; font.pixelSize:10; lineHeight:0.82 }
        Label { text: Qt.formatDate(clock.date,"dd.MM.yyyy")+"\n"+lunar.phase.name+"\n"+lunar.phase.percent+"%"; anchors.verticalCenter: parent.verticalCenter }
    } }
    Component { id: music; Column {
        Label { width: 228; elide: Text.ElideRight; text: Sys.media.title || "Нет воспроизведения" }
        Label { color: card.ink; text: WidgetPrefs.savingPower ? "Спектр выключен · экономия" : !Sys.media.playing ? "Пауза" : WidgetFeeds.spectrum || "Нет сигнала CAVA" }
    } }
    Component { id: events; Column {
        SystemClock { id: eventClock; precision: SystemClock.Minutes }
        Label { visible: !WidgetFeeds.events.length; text:"Ожидание событий" }
        Repeater {
            model: WidgetFeeds.events
            Label {
                required property var modelData
                required property int index
                width: 228
                elide: Text.ElideRight
                opacity: Math.max(0.45, 1 - index*0.1 - Math.max(0,eventClock.date.getTime()-modelData[0])/900000)
                text: Qt.formatTime(new Date(modelData[0]), "HH:mm") + "  " + modelData[1]
            }
        }
    } }
}
