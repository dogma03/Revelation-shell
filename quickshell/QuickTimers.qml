pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import "TimerUtils.js" as Time

QtObject {
    id: timers
    signal showRequested()
    property var entries: []
    property double now: Date.now()
    readonly property string remaining: entries.length ? Time.duration(entries[0].due-now) : ""
    readonly property string runtime: Quickshell.env("XDG_RUNTIME_DIR") || ""
    readonly property FileView store: FileView {
        path: timers.runtime ? timers.runtime+"/revelation-timers.json" : ""
        preload: false
        blockAllReads: true
        blockWrites: true
        atomicWrites: true
        printErrors: false
    }
    Component.onCompleted: {
        if (!runtime) return
        try { entries = Time.valid(JSON.parse(store.text() || "[]"), Date.now()) }
        catch (e) { entries = [] }
        if (entries.length) tick()
    }
    readonly property Timer clock: Timer {
        interval: 1000
        repeat: true
        running: timers.entries.length > 0
        onTriggered: timers.tick()
    }
    function update(rows) {
        entries = rows
        if (runtime) store.setText(JSON.stringify(rows))
    }
    function add(item) {
        if (!item || entries.length >= 8) return
        now = Date.now()
        update(Time.valid(entries.concat([{due:now+item.ms,label:item.label}]),now))
    }
    function remove(item) { update(entries.filter(r => r !== item)) }
    function tick() {
        now = Date.now()
        const expired = entries.filter(r => r.due <= now)
        if (!expired.length) return
        update(entries.filter(r => r.due > now))
        for (const item of expired) {
            const title = WidgetPrefs.label("Время вышло", "Time is up")
            const name = WidgetPrefs.presenting || Sys.telemetry.history.locked ? "" : item.label
            Quickshell.execDetached(["notify-send","-a","Revelation Shell","-i","alarm-symbolic",
                "--", name ? title+" · "+name : title])
        }
    }
    function suggestions(text) {
        const make = (name, comment, fields) => Object.assign({name,comment,icon:"alarm-symbolic"},fields)
        const rows = []
        const prefix = WidgetPrefs.label("таймер ","timer ")
        const value = text.trim().replace(/^\S+\s*/,"")
        if (entries.length >= 8) {
            rows.push(make(WidgetPrefs.label("Уже запущено 8 таймеров","8 timers are running")," ",{hint:true}))
        } else if (value) {
            const item = Time.parse(text)
            rows.push(item
                ? make(Time.duration(item.ms) + (item.label ? " · "+item.label : ""),WidgetPrefs.label("Запустить","Start"),{timer:item})
                : make(WidgetPrefs.label("От 1 секунды до 24 часов","From 1 second to 24 hours"),prefix+WidgetPrefs.label("15м чай","15m tea"),{hint:true}))
        }
        for (const entry of entries)
            rows.push(make(!WidgetPrefs.presenting && entry.label || WidgetPrefs.label("Таймер","Timer"),
                WidgetPrefs.label("Отменить","Cancel"),{cancelTimer:entry}))
        if (!value && entries.length < 8)
            for (const m of [5,15,25]) rows.push(make(m+WidgetPrefs.label(" минут"," minutes"),
                WidgetPrefs.label("Запустить","Start"),{timer:{ms:m*60000,label:""}}))
        return rows
    }
}
