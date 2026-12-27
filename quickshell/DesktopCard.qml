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
    readonly property color ink: Theme.accent
    width: 252
    implicitHeight: body.implicitHeight+18
    height: implicitHeight
    color: Qt.rgba(Theme.surface.r,Theme.surface.g,Theme.surface.b,WidgetPrefs.opacity)
    border.width: WidgetPrefs.asciiShell ? 0 : Theme.edgeWidth
    border.color: Theme.line
    radius: WidgetPrefs.asciiShell ? 0 : Math.max(4, Theme.radius)
    AsciiFrame { visible: WidgetPrefs.asciiShell; ink: Theme.line }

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
                text: card.kind==="cpu" ? WidgetPrefs.label("2 мин · ", "2 min · ")+card.stats.cpu+"%" :
                      card.kind==="processes" ? WidgetPrefs.label("ЦП  /  МиБ","CPU  /  MiB") :
                      card.kind==="ram" ? card.stats.mem+"%" : card.kind==="packets" ? WidgetPrefs.label("/с", "/s") : ""
            }
        }
        Loader {
            sourceComponent: ["activity","latency","topology","ioMap","processes"].includes(card.kind) ? monitorCard
                : card.kind === "artSigil" ? machineCard
                : card.kind.startsWith("art") ? artworkCard
                : ({nowPlaying:nowPlaying, uptime:uptime, inbox:inbox, yearDots:yearDots,
                dayClock:dayClock, week:week, storage:storage, swatches:swatches,
                cpu:cpu,ram:ram,packets:packets,radar:radar,heat:heat,disk:disk,
                tags:tags,moon:moon,music:music,events:events,battery:battery,wifi:wifi,updates:updates})[card.kind]
        }
    }
    Component {
        id: monitorCard
        MonitorCard { kind: card.kind }
    }
    Component {
        id: machineCard
        MachineMark {
            width: 228
            height: 104
            face: WidgetPrefs.asciiFont
            color: WidgetPrefs.asciiColor || card.ink
        }
    }
    Component {
        id: artworkCard
        AsciiCard { kind: card.kind }
    }
    Component {
        id: nowPlaying
        Row {
            spacing: 10
            Rectangle {
                width: 64
                height: 64
                color: Theme.line
                Label {
                    anchors.centerIn: parent
                    visible: !WidgetPrefs.asciiArtwork && artwork.status !== Image.Ready
                    text: "♫"
                    font.pixelSize: 30
                    color: card.ink
                }
                Image {
                    id: artwork
                    anchors.fill: parent
                    readonly property string url: Sys.media.player?.trackArtUrl || ""
                    source: !WidgetPrefs.asciiArtwork && (url.startsWith("file:") || url.startsWith("data:image/")) ? url : ""
                    asynchronous: true
                    sourceSize: Qt.size(128, 128)
                    fillMode: Image.PreserveAspectCrop
                }
                Loader {
                    anchors.fill: parent
                    active: WidgetPrefs.asciiArtwork
                    sourceComponent: AsciiCover { url: artwork.url }
                }
            }
            Column {
                anchors.verticalCenter: parent.verticalCenter
                spacing: 3
                Label {
                    width: 154
                    elide: Text.ElideRight
                    text: Sys.media.title || WidgetPrefs.label("Нет трека", "No track")
                    font.bold: true
                }
                Label {
                    width: 154
                    visible: !!text
                    elide: Text.ElideRight
                    text: Sys.media.artist
                    color: Theme.muted
                }
                Label {
                    visible: Sys.media.active
                    text: Sys.media.playing ? WidgetPrefs.label("▶ Воспроизведение", "▶ Playing") : WidgetPrefs.label("Ⅱ Пауза", "Ⅱ Paused")
                    color: card.ink
                }
            }
        }
    }
    Component {
        id: uptime
        Label {
            readonly property int minutes: Math.floor(card.stats.uptime / 60)
            font.pixelSize: 20
            color: card.ink
            text: Math.floor(minutes / 1440) + WidgetPrefs.label(" д ", " d ")
                + String(Math.floor(minutes / 60) % 24).padStart(2, "0") + WidgetPrefs.label(" ч ", " h ")
                + String(minutes % 60).padStart(2, "0") + WidgetPrefs.label(" мин", " min")
        }
    }
    Component {
        id: inbox
        Column {
            id: summary
            spacing: 4
            readonly property var groups: {
                const counts = new Map()
                for (const entry of Notif.history) {
                    if (entry.read) continue
                    const name = entry.app || WidgetPrefs.label("Прочие", "Other")
                    counts.set(name, (counts.get(name) || 0) + 1)
                }
                const rows = Array.from(counts.entries()).sort((a, b) => b[1] - a[1])
                if (rows.length <= 4) return rows
                return rows.slice(0, 3).concat([[WidgetPrefs.label("Остальные", "Others"),
                    rows.slice(3).reduce((total, row) => total + row[1], 0)]])
            }
            Label {
                visible: !summary.groups.length
                text: WidgetPrefs.label("Всё прочитано", "All caught up")
                color: Theme.muted
            }
            Repeater {
                model: summary.groups
                Row {
                    id: appRow
                    required property var modelData
                    Label { width: 190; elide: Text.ElideRight; text: appRow.modelData[0] }
                    Label { width: 38; horizontalAlignment: Text.AlignRight; color: card.ink; text: appRow.modelData[1] }
                }
            }
        }
    }
    Component {
        id: yearDots
        Column {
            id: year
            spacing: 5
            SystemClock { id: calendar; precision: SystemClock.Hours }
            readonly property int number: calendar.date.getFullYear()
            readonly property real start: Date.UTC(number, 0, 1)
            readonly property int days: (Date.UTC(number + 1, 0, 1) - start) / 86400000
            readonly property int indexToday: (Date.UTC(number, calendar.date.getMonth(), calendar.date.getDate()) - start) / 86400000
            Label {
                text: year.number + "  ·  " + (year.indexToday + 1) + " / " + year.days
                color: card.ink
            }
            Canvas {
                width: 228
                height: 65
                readonly property int today: year.indexToday
                readonly property color past: card.ink
                readonly property color future: Theme.line
                readonly property color current: Theme.fg
                onTodayChanged: requestPaint()
                onPastChanged: requestPaint()
                onFutureChanged: requestPaint()
                onCurrentChanged: requestPaint()
                onPaint: {
                    const ctx = getContext("2d")
                    ctx.clearRect(0, 0, width, height)
                    for (let i = 0; i < year.days; ++i) {
                        ctx.fillStyle = i === today ? current : i < today ? past : future
                        ctx.beginPath()
                        ctx.arc(3 + (i % 38) * 6, 3 + Math.floor(i / 38) * 6.5, i === today ? 3 : 2, 0, Math.PI * 2)
                        ctx.fill()
                    }
                }
            }
        }
    }
    Component {
        id: dayClock
        Column {
            spacing: 5
            SystemClock { id: now; precision: SystemClock.Minutes }
            Row {
                spacing: 12
                Label { text: Qt.formatTime(now.date, "hh:mm"); font.pixelSize: 32; color: card.ink }
                Label {
                    anchors.verticalCenter: parent.verticalCenter
                    text: now.date.toLocaleDateString(WidgetPrefs.locale, "dddd\nd MMM")
                }
            }
            LevelBar { percent: 100 * (now.date.getHours() * 60 + now.date.getMinutes()) / 1440 }
        }
    }
    Component {
        id: week
        Row {
            id: days
            SystemClock { id: today; precision: SystemClock.Hours }
            readonly property int weekday: (today.date.getDay() + 6) % 7
            spacing: 3
            Repeater {
                model: 7
                Column {
                    id: day
                    required property int index
                    readonly property bool selected: index === days.weekday
                    readonly property date dateValue: {
                        const date = new Date(today.date.getTime())
                        date.setDate(date.getDate() + index - days.weekday)
                        return date
                    }
                    spacing: 4
                    Label {
                        width: 30
                        horizontalAlignment: Text.AlignHCenter
                        text: day.dateValue.toLocaleDateString(WidgetPrefs.locale, "ddd")
                        color: day.selected ? card.ink : Theme.muted
                    }
                    Rectangle {
                        width: 30
                        height: 26
                        color: day.selected ? card.ink : Theme.line
                        Label {
                            anchors.centerIn: parent
                            text: day.dateValue.getDate()
                            color: day.selected ? Theme.bg : Theme.fg
                        }
                    }
                }
            }
        }
    }
    Component {
        id: storage
        Column {
            id: space
            readonly property var capacity: WidgetFeeds.storage
            spacing: 7
            Label {
                text: space.capacity ? WidgetPrefs.label("Свободно ", "Free ")
                    + (space.capacity.free / 1073741824).toLocaleString(WidgetPrefs.locale, "f", 1)
                    + " / " + (space.capacity.total / 1073741824).toLocaleString(WidgetPrefs.locale, "f", 1) + WidgetPrefs.label(" ГиБ", " GiB") : "—"
                width: 228
                wrapMode: Text.Wrap
            }
            LevelBar { percent: space.capacity ? 100 * space.capacity.free / space.capacity.total : 0 }
        }
    }
    Component {
        id: swatches
        Column {
            spacing: 6
            Grid {
                columns: 8
                spacing: 4
                Repeater {
                    model: 16
                    Rectangle {
                        required property int index
                        width: 25
                        height: 16
                        color: Theme.wal.scheme?.colors["color" + index] ?? (index % 2 ? Theme.line : card.ink)
                    }
                }
            }
            Label { text: WidgetPrefs.label("Акцент  ", "Accent  ") + card.ink.toString().toUpperCase(); color: card.ink }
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
                    text: rate >= 0 ? rate.toLocaleString(WidgetPrefs.locale, "f", 1) : "—"
                    color: card.ink
                }
            }
        }
    } }
    Component { id: radar; Row {
        spacing: 10
        Label { color: card.ink; text: Art.radar(WidgetFeeds.traffic); font.pixelSize: 11; lineHeight: 0.85 }
        Label { anchors.verticalCenter: parent.verticalCenter; text: "↓ "+Art.rate(WidgetFeeds.sample.net?.[0], WidgetPrefs.language)+"\n↑ "+Art.rate(WidgetFeeds.sample.net?.[1], WidgetPrefs.language) }
    } }
    Component {
        id: heat
        Flow {
            width: 228
            spacing: 8
            Repeater {
                id: sensors
                readonly property var readings: WidgetFeeds.sample.temps || []
                model: readings.length
                Row {
                    id: sensor
                    required property int index
                    readonly property var value: sensors.readings[index] || ["",0]
                    spacing: 6
                    Label {
                        text: sensor.value[0]
                        color: card.ink
                        width: Math.min(implicitWidth, 228 - readingValue.width - sensor.spacing)
                        elide: Text.ElideRight
                    }
                    Label {
                        id: readingValue
                        readonly property real degrees: sensor.value[1]
                        text: "░▒▓█"[Math.min(3, Math.max(0, Math.floor((degrees - 30) / 16)))] + degrees + "°"
                    }
                }
            }
            Label {
                visible: sensors.count === 0
                text: WidgetPrefs.label("Нет показаний датчиков", "No sensor readings")
            }
        }
    }
    Component { id: disk; Column {
        Label { text: WidgetPrefs.label("Чт ", "R ")+Art.strip(WidgetFeeds.disks.map(d=>d[0])); color: card.ink }
        Label { text: WidgetPrefs.label("Зп ", "W ")+Art.strip(WidgetFeeds.disks.map(d=>d[1])); color: Theme.warn }
        Label { text: Art.rate(WidgetFeeds.sample.disk?.[0], WidgetPrefs.language)+"  /  "+Art.rate(WidgetFeeds.sample.disk?.[1], WidgetPrefs.language) }
    } }
    Component { id: tags; Item {
        id: orbit
        width: 228; height: entries.length ? 96 : 20
        readonly property var entries: MangoTags.forOutput(card.output)
        Label { visible: !orbit.entries.length; text: WidgetPrefs.label("Нет тегов на этом выходе", "No tags on this output") }
        Repeater {
            model: orbit.entries.length
            Row {
                required property int index
                readonly property var tag: orbit.entries[index]
                readonly property real angle: 2*Math.PI*index/Math.max(1,orbit.entries.length) - Math.PI/2
                x: orbit.width/2-width/2+Math.cos(angle)*78
                y: orbit.height/2-height/2+Math.sin(angle)*34
                spacing: 2
                Label {
                    text: parent.tag?.id ?? ""
                    font.bold: !!parent.tag?.active
                    color: font.bold ? card.ink : Theme.muted
                }
                readonly property var apps: tag?.apps || []
                Repeater {
                    model: parent.apps.slice(0,2)
                    Item {
                        required property string modelData
                        width: 12; height: 14
                        Image {
                            id: icon
                            anchors.fill: parent
                            asynchronous: true
                            sourceSize: Qt.size(24,24)
                            source: Quickshell.iconPath(DesktopEntries.heuristicLookup(parent.modelData)?.icon || parent.modelData,true)
                            fillMode: Image.PreserveAspectFit
                        }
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
        readonly property var phase: Art.moon(clock.date, WidgetPrefs.language)
        spacing: 8
        Label { color: card.ink; text:lunar.phase.art; font.pixelSize:10; lineHeight:0.82 }
        Label { text: clock.date.toLocaleDateString(WidgetPrefs.locale, Locale.ShortFormat)+"\n"+lunar.phase.name+"\n"+lunar.phase.percent+"%"; anchors.verticalCenter: parent.verticalCenter }
    } }
    Component { id: music; Column {
        Label { width: 228; elide: Text.ElideRight; text: Sys.media.title || WidgetPrefs.label("Нет воспроизведения", "Nothing playing") }
        Label { color: card.ink; text: WidgetPrefs.savingPower ? WidgetPrefs.label("Спектр выключен · экономия", "Spectrum off · power saving") : !Sys.media.playing ? WidgetPrefs.label("Пауза", "Pause") : WidgetFeeds.spectrum || WidgetPrefs.label("Нет сигнала CAVA", "No CAVA signal") }
    } }
    component LevelBar: Rectangle {
        required property real percent
        width: 228
        height: 4
        color: Theme.line
        Rectangle {
            width: parent.width * Math.max(0, Math.min(100, parent.percent)) / 100
            height: parent.height
            color: card.ink
        }
    }
    Component {
        id: battery
        Column {
            spacing: 6
            LevelBar { visible: card.stats.bat >= 0; percent: card.stats.bat }
            BatteryContent { visible: card.stats.bat >= 0 }
            Label {
                visible: card.stats.bat < 0
                text: WidgetPrefs.label("Нет данных о батарее", "No battery data")
            }
        }
    }
    Component {
        id: wifi
        Column {
            spacing: 6
            Label {
                width: 228
                elide: Text.ElideRight
                text: !Net.available ? WidgetPrefs.label("Нет Wi-Fi адаптера", "No Wi-Fi adapter")
                    : !Net.enabled ? WidgetPrefs.label("Wi-Fi выключен", "Wi-Fi is off")
                    : Net.connected ? Net.connectedName : WidgetPrefs.label("Нет подключения", "Disconnected")
            }
            LevelBar { visible: Net.connected && Net.enabled; percent: Net.signalPct }
            Label {
                visible: Net.connected && Net.enabled
                text: WidgetPrefs.label("Уровень сигнала · ", "Signal strength · ") + Net.signalPct + "%"
            }
        }
    }
    Component {
        id: updates
        Column {
            spacing: 4
            Label {
                text: WidgetFeeds.pendingUpdates < 0 ? "—" : String(WidgetFeeds.pendingUpdates)
                color: card.ink
                font.pixelSize: 22
            }
            Label {
                width: 228
                wrapMode: Text.Wrap
                text: WidgetFeeds.updateError === "missing" ? WidgetPrefs.label("Нужен pacman-contrib", "Install pacman-contrib")
                    : WidgetFeeds.updateError ? WidgetPrefs.label("Не удалось обновить данные", "Could not refresh count")
                    : WidgetFeeds.updateCheck.running ? WidgetPrefs.label("Проверка…", "Checking…")
                    : WidgetFeeds.pendingUpdates === 0 ? WidgetPrefs.label("Всё актуально", "Up to date")
                    : WidgetPrefs.label("Доступно в репозиториях", "Available in repositories")
            }
        }
    }
    Component { id: events; Column {
        SystemClock { id: eventClock; precision: SystemClock.Minutes }
        Label { visible: !WidgetFeeds.events.length; text:WidgetPrefs.label("Ожидание событий", "Waiting for events") }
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
