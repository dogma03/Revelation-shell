import QtQuick
import Quickshell
import Quickshell.Wayland

// Shares the existing telemetry pipe and sample clock. Each view is a reader,
// so adding another screen never doubles the recorded time.
QtObject {
    id: history
    signal command(string line)
    property bool connected: false
    property bool locked: false
    readonly property bool tracking: connected && WidgetPrefs.activityTracking
    readonly property bool charting: connected && WidgetPrefs.batteryHistory
    readonly property bool ageing: connected && WidgetPrefs.healthHistory
    readonly property bool lifetimeVisible: connected && WidgetPrefs.enabled("lifetime")
    // Once tracking has started, a full-screen game may cover the desktop
    // until shutdown. Keep the five-minute checkpoint on existing telemetry
    // ticks without retaining the hidden card or adding a timer.
    readonly property bool lifetimeTracking: lifetimeVisible || (!!lifetime && connected
        && !WidgetPrefs.sessionLocked && WidgetPrefs.widgetAllowed("lifetime")
        && Quickshell.screens.some(screen =>
            WidgetPrefs.position(WidgetPrefs.widgetByKey.get("lifetime"),screen.name) > 0))
    property var lifetime: null
    property bool lifetimeError: false
    property bool lifetimePending: false
    property double lifetimeCheckpoint: 0
    onLifetimeVisibleChanged: if (lifetimeVisible && !lifetime && !lifetimePending) readLifetime()
    function readLifetime() {
        if (!lifetimeVisible || clearResults.lifetime === "pending") return
        lifetimePending = true
        lifetimeError = false
        command("lifetime read")
    }
    // [boot id, tracking start (ms), boots, accumulated seconds, last uptime].
    // The first boot starts at activation. Reloading or adding a screen does
    // not count a boot twice. Wall-clock corrections cannot inflate uptime.
    function resumeLifetime(data, now) {
        lifetimePending = false
        if (!lifetimeVisible) return
        const saved = data?.record
        const bootId = value => typeof value === "string" && /^[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12}$/.test(value)
        const valid = n => Number.isSafeInteger(n) && n >= 0
        if (!bootId(data?.boot) || !valid(data.seconds) ||
                (saved !== null && (!Array.isArray(saved) || saved.length !== 5 || !bootId(saved[0])
                || !saved.slice(1).every(valid) || !saved[1] || !saved[2] || saved[1] > 8640000000000000
                || (saved[0] === data.boot && saved[4] > data.seconds)))) {
            lifetimeError = true
            return
        }
        const same = saved && saved[0] === data.boot
        lifetime = {
            boot: data.boot, installed: data.installed, since: saved ? saved[1] : now,
            boots: saved ? saved[2] + (same ? 0 : 1) : 1,
            base: saved ? saved[3] - (same ? saved[4] : 0) : -data.seconds,
            seconds: data.seconds
        }
        lifetimeCheckpoint = same ? saved[4] : -300
        saveLifetime(data.seconds)
    }
    function saveLifetime(seconds) {
        const data = lifetime
        if (!lifetimeTracking || !data || lifetimeError || clearResults.lifetime === "pending"
                || seconds < lifetimeCheckpoint + 300 || seconds < data.seconds) return
        lifetimeCheckpoint = seconds
        command("lifetime " + JSON.stringify([data.boot,data.since,data.boots,data.base+seconds,seconds]))
    }
    readonly property bool diagnosing: connected && WidgetPrefs.stallLogging
    signal requestSample()
    property bool wearReady: false
    property bool stallsReady: false
    property var wear: []
    property var stalls: []
    property double lastBeat: 0
    property int measuredDelay: 0
    property string lastAction: ""
    property double actionTime: 0
    property var matched: []
    function mark(key, now = Date.now()) {
        if (!heartbeat.running || !Object.prototype.hasOwnProperty.call(WidgetPrefs.stallNames,key)) return
        lastAction = key
        actionTime = now
    }
    readonly property Connections interactions: Connections {
        target: WidgetPrefs
        enabled: history.diagnosing
        function onInteraction(key) { history.mark(key) }
    }
    property bool appsReady: false
    property bool batteryReady: false
    property bool ioError: false
    property var clearResults: ({})
    onConnectedChanged: if (!connected) {
        clearResults = ({})
        lifetime = null
        lifetimePending = false
    }
    property var apps: []
    property var battery: []
    property string today: ""
    property double since: 0
    property double lastSave: 0
    property string previous: ""
    property bool dirty: false
    readonly property IdleMonitor idle: IdleMonitor {
        enabled: !WidgetPrefs.maximumSaving && (history.tracking || history.diagnosing)
        timeout: 60
        respectInhibitors: false
    }
    readonly property string current: {
        if (!tracking || !appsReady || locked || WidgetPrefs.maximumSaving || idle.isIdle || WidgetPrefs.presenting) return ""
        const window = ToplevelManager.activeToplevel
        const id = window?.activated ? window.appId || "" : ""
        return id.replace(/[\u0000-\u001f\u007f]/g,"").trim().slice(0,128)
    }
    onCurrentChanged: account(Date.now(), current)
    onTrackingChanged: {
        if (!tracking && appsReady) {
            account(Date.now(), "")
            if (connected) saveDay()
        }
        appsReady = false
        apps = []
        if (tracking) command("activity read")
    }
    onChartingChanged: {
        batteryReady = false
        battery = []
        if (charting) command("battery read")
    }

    onAgeingChanged: {
        wearReady = false
        wear = []
        if (ageing) command("wear read")
    }
    onDiagnosingChanged: {
        stallsReady = false
        measuredDelay = 0
        stalls = []
        if (diagnosing) command("stalls read")
    }
    // Excess wait on the GUI event loop, not compositor FPS. Stop the probe
    // while idle or suspended and discard long gaps (sleep, wall clock changes).
    readonly property Timer heartbeat: Timer {
        interval: 48
        running: history.diagnosing && history.stallsReady && !history.idle.isIdle
            && !history.locked && !WidgetPrefs.savingPower && !WidgetPrefs.presenting
        repeat: true
        onRunningChanged: {
            history.lastBeat = 0
            history.measuredDelay = 0
            history.lastAction = ""
            history.matched = []
        }
        onTriggered: history.beat(Date.now(),interval)
    }
    function beat(now,interval) {
        const first = !lastBeat
        const gap = now - lastBeat - interval
        lastBeat = now
        if (first || !stallsReady || clearResults.stalls === "pending" || gap < WidgetPrefs.stallThreshold
            || gap > 5000 || measuredDelay) return
        if (stalls.length && now - stalls[stalls.length-1][0] < 1500) return
        measuredDelay = gap
        const age = now - actionTime
        matched = lastAction && age >= 0 && age <= gap + 1200 ? [lastAction,age] : []
        requestSample()
    }
    function sampleLoad(now,cpu,mem) {
        if (!measuredDelay || !stallsReady) return
        const delay = measuredDelay
        measuredDelay = 0
        if (clearResults.stalls === "pending" || !heartbeat.running || now-lastBeat>5000) return
        stalls = stalls.filter(row => row[0] > now-86400000 && row[0] < now)
            .slice(-47).concat([[now,delay,cpu,mem].concat(matched)])
        command("stalls " + JSON.stringify(stalls))
    }
    function sampleWear(now,health,cycles,full,design,unit) {
        if (!wearReady || !ageing || clearResults.wear === "pending"
            || !(health > 0 && health <= 200)) return
        const last = wear[wear.length-1]
        if (last && day(last[0]) === day(now)) return
        const next = [now,health,cycles,full,design,unit]
        wear = wear.filter(p => p[0] > now-365*86400000 && p[0] < now)
            .slice(-364).concat([next])
        command("wear " + JSON.stringify(wear))
    }
    function day(ms) { return Qt.formatDate(new Date(ms), "yyyy-MM-dd") }
    function saveDay() {
        if (!appsReady || !dirty || !connected || clearResults.activity === "pending") return
        command("activity " + JSON.stringify([today, apps]))
        dirty = false
        lastSave = Date.now()
    }
    function account(now, next) {
        if (!appsReady) return
        const date = day(now)
        if (today !== date) {
            today = date
            apps = []
            dirty = true
            const midnight = new Date(now)
            midnight.setHours(0,0,0,0)
            since = Math.max(since, midnight.getTime())
        }
        const dt = now - since
        // Skip clock jumps, time spent asleep and stalled telemetry.
        if (previous && dt > 0 && dt < 90000) {
            const rows = apps.slice()
            const index = rows.findIndex(item => item[0] === previous)
            if (index >= 0) rows[index] = [previous,rows[index][1]+dt]
            else if (rows.length < 256) rows.push([previous,dt])
            apps = rows.sort((a,b) => b[1]-a[1])
            dirty = true
        }
        since = now
        previous = next
        if (now-lastSave >= 60000 || now < lastSave || locked || WidgetPrefs.maximumSaving || idle.isIdle || WidgetPrefs.presenting)
            saveDay()
    }
    function receive(line) {
        if (line.startsWith("cleared ")) {
            const [, name, result] = line.split(" ")
            if (clearResults[name] !== "pending") return
            clearResults[name] = result === "ok" ? "ok" : "failed"
            if (result === "ok") {
                if (name === "lifetime") readLifetime()
                if (name === "activity" && tracking && !appsReady) receive("activity null")
                if (name === "battery" && charting && !batteryReady) receive("battery null")
                if (name === "wear" && ageing && !wearReady) receive("wear null")
                if (name === "stalls" && diagnosing && !stallsReady) receive("stalls null")
            } else {
                ioError = true
                if (name === "lifetime") readLifetime()
                if ((name === "activity" && tracking) || (name === "battery" && charting)
                        || (name === "wear" && ageing) || (name === "stalls" && diagnosing))
                    command(name + " read")
            }
            return
        }
        const split = line.indexOf(" ")
        const name = line.slice(0,split)
        // A read requested before deletion may still be in the pipe.
        if (clearResults[name] === "pending") return
        let data
        if (name === "lifetime") {
            try { data = JSON.parse(line.slice(split+1)) }
            catch (err) { lifetimeError = true; lifetimePending = false; return }
            resumeLifetime(data, Date.now())
            return
        }
        try { data = JSON.parse(line.slice(split+1)) }
        catch (err) { ioError = true; return }
        const now = Date.now()
        if (name === "activity" && tracking) {
            today = day(now)
            const fresh = Array.isArray(data) && data[0] === today && Array.isArray(data[1])
            apps = fresh ? data[1].filter(row => Array.isArray(row) && typeof row[0] === "string"
                && row[0].length <= 128 && Number.isFinite(row[1]) && row[1] > 0 && row[1] <= 90000000).slice(0,256) : []
            since = now
            previous = ""
            lastSave = now
            dirty = !fresh && data !== null
            appsReady = true
            previous = current
            if (dirty) saveDay()
        } else if (name === "battery" && charting) {
            battery = Array.isArray(data) ? data.filter(p => Array.isArray(p) && (p.length === 3 || (p.length === 4
                && WidgetPrefs.powerModes.includes(p[3])))
                && p.slice(0,3).every(Number.isFinite) && p[0] <= now && p[0] > now-86400000
                && p[1] >= 0 && p[1] <= 100).slice(-289) : []
            batteryReady = true
        } else if (name === "wear" && ageing) {
            wear = Array.isArray(data) ? data.filter(p => Array.isArray(p) && p.length === 6
                && p.slice(0,5).every(Number.isFinite) && p[0] <= now && p[0] > now-365*86400000
                && p[1] > 0 && p[1] <= 200 && ["Wh","mAh","-"].includes(p[5])).slice(-365) : []
            wearReady = true
            requestSample()
        } else if (name === "stalls" && diagnosing) {
            stalls = Array.isArray(data) ? data.filter(p => WidgetPrefs.validStall(p)
                && p[0] <= now && p[0] > now-86400000).slice(-48) : []
            stallsReady = true
        }
    }
    function sample(now, percent, watts) {
        if (lifetimeTracking && lifetime) saveLifetime(Sys.telemetry.uptime)
        if (tracking) account(now, current)
        if (!batteryReady || !charting || clearResults.battery === "pending"
            || !(percent >= 0 && percent <= 100)) return
        const last = battery.length ? battery[battery.length-1][0] : 0
        if (now >= last && now-last < 300000) return
        battery = battery.filter(p => p[0] > now-86400000 && p[0] < now)
            .slice(-288).concat([[now,percent,Number.isFinite(watts) ? watts : -1,WidgetPrefs.powerMode]])
        command("battery " + JSON.stringify(battery))
    }
    function clearStatus(name) {
        return connected && ["activity","battery","wear","stalls","lifetime"].includes(name) ? clearResults[name] || "failed" : "failed"
    }
    function clear(name) {
        if (!connected || !["activity","battery","wear","stalls","lifetime"].includes(name)) return false
        if (clearResults[name] === "pending") return true
        clearResults[name] = "pending"
        if (name === "lifetime") { lifetime = null; lifetimePending = false; lifetimeError = false }
        else if (name === "battery") battery = []
        else if (name === "wear") wear = []
        else if (name === "stalls") { stalls = []; measuredDelay = 0 }
        else {
            apps = []
            since = Date.now()
            dirty = false
        }
        ioError = false
        command(name + " clear")
        return true
    }
    function duration(ms) {
        const m = Math.floor(ms/60000)
        if (!m) return "<1 " + WidgetPrefs.label("мин","min")
        return (m >= 60 ? Math.floor(m/60) + WidgetPrefs.label(" ч "," h ") : "")
            + m%60 + WidgetPrefs.label(" мин"," min")
    }
}
