import QtQuick
import Quickshell

// Both legs use the same duration and a fresh sample, regardless of panel
// refresh rate. Only the integrator and the two results live in the shell.
QtObject {
    id: trial
    property bool connected: false
    property bool locked: false
    property string running: ""
    property string error: ""
    property var a: null
    property var b: null
    property var configuration: null
    property int duration: 0
    property double started: 0
    property double last: 0
    property double power: 0
    property double area: 0
    property int count: 0
    signal requestSample()
    onLockedChanged: if (locked && running) stop("locked")
    onConnectedChanged: if (!connected && running) stop("disconnected")

    readonly property Timer clock: Timer {
        running: !!trial.running
        repeat: true
        interval: 5000
        onTriggered: {
            if (Date.now()-trial.last > 15000) trial.stop("gap")
            else trial.requestSample()
        }
    }
    function settings() {
        const widgets = new Set()
        const screens = WidgetPrefs.desktopWidgetsEnabled ? Quickshell.screens : []
        for (const screen of screens) {
            const layout = WidgetPrefs.layout(screen.name)
            for (const item of WidgetPrefs.catalog)
                if (WidgetPrefs.zoneOf(item,layout) && WidgetPrefs.widgetAllowed(item[0])) widgets.add(item[0])
        }
        return {
            mode:WidgetPrefs.powerMode, minimal:WidgetPrefs.minimalBar,
            widgets:Array.from(widgets).sort(), pause:WidgetPrefs.pauseCovered,
            panels:WidgetPrefs.panelEffect, speed:WidgetPrefs.panelSpeed,
            ascii:WidgetPrefs.asciiEnabled, wave:WidgetPrefs.edgeWave, wallpaper:WidgetPrefs.asciiWallpaperMode,
            effects:["asciiShell","asciiVolume","asciiBrightness","asciiNotifications","asciiLauncher","asciiPower",
                     "asciiArtwork","asciiLowBattery","asciiRepel","asciiClock","asciiMusic","asciiTransition"].filter(key => WidgetPrefs.ascii(key)),
            lighting: WidgetPrefs.keyboardLight && !WidgetPrefs.ultraSaving ? [WidgetPrefs.lightStyle,WidgetPrefs.lightSlot,WidgetPrefs.lightTempo,
                WidgetPrefs.lightBrightness,WidgetPrefs.lightBrighten,WidgetPrefs.lightCalibration,
                WidgetPrefs.lightNotifications,WidgetPrefs.lightLayout,WidgetPrefs.lightUseOpenRGB,WidgetPrefs.lightAllKeyboards] : [],
            motion:[WidgetPrefs.asciiSpeed,WidgetPrefs.asciiDensity,WidgetPrefs.systemScan],
            shade:WidgetPrefs.panelShade, rotate:WidgetPrefs.rotateWallpaper,
            bar:WidgetPrefs.barGroups.map(group => group.join(",")).join("/"),
            hide:WidgetPrefs.autoHideBar, heat:WidgetPrefs.thermalMonitoring, tracking:WidgetPrefs.backgroundTracking && !WidgetPrefs.maximumSaving
        }
    }
    function stop(reason) {
        running = ""
        configuration = null
        error = reason
    }
    function command(action, watts, available, now = Date.now()) {
        if (action === "clear") {
            stop("")
            a = null
            b = null
        } else if (action === "cancel") {
            stop("")
        } else if (!running && (["startA60","startA180","startA300"].includes(action) || (action === "startB" && a))) {
            if (locked || !connected || !WidgetPrefs.settingsLoaded) {
                error = locked ? "locked" : "disconnected"
            } else {
                duration = action === "startB" ? a.seconds : Number(action.slice(6))
                last = now
                started = 0
                count = 0
                area = 0
                error = ""
                configuration = settings()
                running = action === "startB" ? "B" : "A"
                requestSample()
            }
        }
        return JSON.stringify({a,b,running,error,available,watts:available ? watts : 0,
                               seconds:duration,elapsed:running && count ? Math.max(0,(last-started)/1000) : 0})
    }
    function measure(now, watts, available) {
        if (!running) return
        if (!available || !Number.isFinite(watts) || watts <= 0) { stop("battery"); return }
        if (now < last || now-last > 15000) { stop("gap"); return }
        if (JSON.stringify(configuration) !== JSON.stringify(settings())) { stop("changed"); return }
        if (!count) {
            started = last = now
            power = watts
            count = 1
            return
        }
        if (now === last) return
        // Integrate to the exact end, interpolating a final partial interval.
        const end = started + duration*1000
        const dt = Math.min(now,end)-last
        const finalWatts = power + (watts-power)*dt/(now-last)
        area += (power+finalWatts)*0.5*dt
        power = watts
        last = now
        count++
        if (now >= end) {
            const result = {watts:area/(duration*1000),settings:configuration,seconds:duration,count}
            if (running === "A") {
                a = result
                b = null
            } else {
                b = result
            }
            stop("")
        }
    }
}
