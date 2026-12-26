pragma ComponentBehavior: Bound
import QtQuick

Column {
    id: chart
    required property var points
    property var wear: []
    readonly property var choices: (WidgetPrefs.batteryHistory ? ["charge","power"] : [])
        .concat(WidgetPrefs.healthHistory ? ["wear"] : [])
    property string requested: "charge"
    readonly property string mode: choices.includes(requested) ? requested : choices[0] || "charge"
    readonly property bool daily: mode === "wear"
    readonly property bool watts: mode === "power"
    readonly property var source: daily ? wear : points
    readonly property double end: source.length ? source[source.length-1][0] : Date.now()
    property int hours: 6
    property int days: 90
    readonly property double period: (daily ? days*24 : hours)*3600000
    readonly property var shown: source.filter(p => p[0] >= end-period && p[0] <= end)
    readonly property var valid: watts ? shown.filter(p => p[2] > 0) : shown
    readonly property real maxValue: daily || watts
        ? Math.max(5,Math.ceil(Math.max(0,...valid.map(p => value(p)))/5)*5) : 100
    readonly property var selected: {
        if (!cursor.hovered || !valid.length) return null
        const date = end - period*(1 - cursor.point.position.x/Math.max(1,plot.width))
        return valid.reduce((a,b) => Math.abs(a[0]-date)<Math.abs(b[0]-date) ? a : b)
    }
    readonly property string unit: watts ? WidgetPrefs.label(" Вт"," W") : "%"
    readonly property var averages: {
        if (!watts) return []
        const names = {performance:WidgetPrefs.label("Производительность","Performance"),
            balanced:WidgetPrefs.label("Баланс","Balanced"),eco:WidgetPrefs.label("Экономия","Power saving"),
            ultra:WidgetPrefs.label("Макс. экономия","Ultra saving")}
        const rows = []
        for (const key of Object.keys(names)) {
            const data = valid.filter(p => p[3] === key)
            if (data.length) rows.push({name:names[key],count:data.length,
                avg:data.reduce((n,p) => n+p[2],0)/data.length})
        }
        return rows
    }
    spacing: 7
    function value(row) { return daily ? Math.max(0,100-row[1]) : watts ? row[2] : row[1] }
    function time(ms) { return daily ? Qt.formatDate(new Date(ms),"dd.MM.yy") : Qt.formatTime(new Date(ms),"hh:mm") }
    function position(t) { return Math.round(plot.width*(1-(end-t)/period)) }
    function number(v) { return Number(v).toLocaleString(WidgetPrefs.locale,"f",mode==="charge" ? 0 : 1) }
    component Small: Text {
        font.family: Theme.mono
        font.pixelSize: Theme.fontSize-1
        color: Theme.muted
        elide: Text.ElideRight
    }
    component Tab: Rectangle {
        required property bool selected
        required property string title
        signal clicked()
        height: 24
        width: caption.implicitWidth+18
        color: selected ? Theme.accent : hover.hovered ? Theme.line : Theme.bg
        Small {
            id: caption
            anchors.centerIn: parent
            text: parent.title
            color: parent.selected ? Theme.bg : Theme.fg
        }
        TapHandler { onTapped: parent.clicked() }
        HoverHandler { id: hover; cursorShape: Qt.PointingHandCursor }
    }
    Row {
        spacing: 4
        Repeater {
            model: chart.choices
            Tab {
                required property string modelData
                selected: chart.mode === modelData
                title: ({charge:WidgetPrefs.label("Заряд","Charge"), power:WidgetPrefs.label("Расход","Power draw"),
                         wear:WidgetPrefs.label("Износ","Wear")})[modelData]
                onClicked: chart.requested = modelData
            }
        }
    }
    Item {
        width: parent.width
        height: 24
        Small {
            width: parent.width-options.width-4
            anchors.verticalCenter: parent.verticalCenter
            text: chart.selected ? chart.time(chart.selected[0])+"   "+chart.number(chart.value(chart.selected))+chart.unit
                + (chart.mode==="charge" && chart.selected[2]>0 ? "  "+chart.selected[2].toLocaleString(WidgetPrefs.locale,"f",1)+WidgetPrefs.label(" Вт"," W") : "")
                : chart.daily ? WidgetPrefs.label("Износ аккумулятора","Battery wear")
                : chart.watts ? WidgetPrefs.label("Работа от батареи","On battery") : WidgetPrefs.label("История заряда","Charge history")
            color: chart.selected ? Theme.accent : Theme.fg
        }
        Row {
            id: options
            anchors.right: parent.right
            spacing: 4
            Repeater {
                model: chart.daily ? [7,90,365] : [1,6,24]
                Tab {
                    required property int modelData
                    title: modelData + (chart.daily ? WidgetPrefs.label(" д"," d") : WidgetPrefs.label(" ч"," h"))
                    selected: modelData === (chart.daily ? chart.days : chart.hours)
                    onClicked: { if (chart.daily) chart.days = modelData; else chart.hours = modelData }
                }
            }
        }
    }
    Canvas {
        id: plot
        width: parent.width
        height: 96
        readonly property var samples: chart.shown
        readonly property string kind: chart.mode
        readonly property color ink: Theme.accent
        readonly property color grid: Theme.line
        onKindChanged: requestPaint()
        onSamplesChanged: requestPaint()
        onInkChanged: requestPaint()
        onGridChanged: requestPaint()
        onPaint: {
            const ctx = getContext("2d")
            ctx.clearRect(0,0,width,height)
            ctx.fillStyle = grid
            for (let i=0;i<=4;++i) ctx.fillRect(0,3+i*22,width,1)
            ctx.lineWidth = 2
            ctx.strokeStyle = ink
            ctx.fillStyle = ink
            ctx.beginPath()
            let previous = 0
            for (const p of samples) {
                if (chart.watts && !(p[2] > 0)) { previous = 0; continue }
                const x = Math.max(2,Math.min(width-2,chart.position(p[0])))
                const y = Math.round(91-88*chart.value(p)/chart.maxValue)
                if (previous && p[0]-previous < (chart.daily ? 172800000 : 720000)) ctx.lineTo(x,y)
                else ctx.moveTo(x,y)
                ctx.fillRect(x-1,y-1,3,3)
                previous = p[0]
            }
            ctx.stroke()
        }
        HoverHandler { id: cursor }
        Rectangle {
            visible: !!chart.selected
            x: chart.selected ? Math.min(parent.width-1,chart.position(chart.selected[0])) : 0
            height: parent.height
            width: 1
            color: Theme.fg
        }
        Small {
            anchors.centerIn: parent
            visible: chart.valid.length < 2
            text: chart.daily ? WidgetPrefs.label("Один замер в сутки","One sample per day")
                : chart.watts ? WidgetPrefs.label("Замер при разряде каждые 5 минут","Sampled every 5 min on battery")
                : WidgetPrefs.label("Замер каждые 5 минут","Sampled every 5 minutes")
        }
    }
    Item {
        width: parent.width
        height: 16
        Small { text: chart.time(chart.end-chart.period) }
        Small { anchors.horizontalCenter: parent.horizontalCenter; text: "0 – "+chart.maxValue+chart.unit }
        Small { anchors.right: parent.right; text: chart.time(chart.end) }
    }
    Small {
        width: parent.width
        visible: chart.daily && chart.valid.length > 0
        readonly property var point: chart.selected || chart.valid[chart.valid.length-1]
        text: !point ? "" : chart.time(point[0]) + "    " + chart.number(chart.value(point)) + "%"
            + (point[3]>0 ? "    "+point[3].toLocaleString(WidgetPrefs.locale,"f",point[5]==="Wh" ? 1 : 0)
                + (point[5]==="Wh" ? WidgetPrefs.label(" Вт·ч"," Wh") : WidgetPrefs.label(" мА·ч"," mAh")) : "")
            + (point[2]>=0 ? WidgetPrefs.label("    Циклы ","    Cycles ")+point[2] : "")
    }
    Small {
        visible: chart.averages.length>0
        text: WidgetPrefs.label("В среднем по режимам · число замеров","Mean by power mode · sample count")
    }
    Repeater {
        model: chart.averages
        Item {
            id: mean
            required property var modelData
            width: chart.width
            height: 22
            Small { text: mean.modelData.name + "  ·  " + mean.modelData.count }
            Small { anchors.right: parent.right; text: chart.number(mean.modelData.avg)+chart.unit; color: Theme.accent }
            Rectangle {
                anchors.bottom: parent.bottom
                width: parent.width*mean.modelData.avg/chart.maxValue
                height: 2; color: Theme.accent
            }
        }
    }
}
