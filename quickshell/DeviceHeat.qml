import QtQuick

QtObject {
    id: heat
    property bool connected: false
    readonly property bool enabled: WidgetPrefs.thermalMonitoring
    readonly property bool alerts: WidgetPrefs.thermalAlerts
    property var devices: []
    property var alarms: ({})
    property double lastRead: 0
    property double requestedAt: 0
    signal requested()
    signal warning(string kind, string label, int degrees)
    onEnabledChanged: {
        devices = []
        alarms = ({})
        lastRead = 0
        requestedAt = 0
    }
    onAlertsChanged: if (!alerts) alarms = ({})
    onConnectedChanged: if (!connected) requestedAt = 0

    readonly property Timer clock: Timer {
        interval: WidgetPrefs.savingPower ? 60000 : 15000
        running: heat.enabled && heat.connected
        repeat: true
        triggeredOnStart: true
        onTriggered: heat.request(Date.now())
    }
    function request(now) {
        if (!connected || (requestedAt && now >= requestedAt && now-requestedAt < 5000)) return
        requestedAt = now
        requested()
    }
    function snapshot(now = Date.now()) {
        // With monitoring off there is no periodic sampling outside Control.
        if (!lastRead || now < lastRead || now-lastRead > (enabled ? clock.interval+5000 : 4000))
            request(now)
        return JSON.stringify({connected, pending:!!requestedAt && now-requestedAt < 2000,
                               enabled, devices:connected ? devices : [], at:lastRead})
    }
    function receive(values, now = Date.now()) {
        requestedAt = 0
        lastRead = now
        const next = []
        const states = {}
        for (const item of values) {
            if (!["ssd","gpu"].includes(item.kind) || !Number.isFinite(item.c)) continue
            const limit = WidgetPrefs.heatLimit(item.kind)
            const previous = devices.find(d => d.id === item.id)
            const points = enabled ? (previous?.points || []).filter(v => v[0] >= now-1800000 && v[0] < now).slice(-120) : []
            if (enabled) points.push([now,item.c])
            next.push({id:item.id,kind:item.kind,label:item.label,c:item.c,points})
            if (!alerts) continue
            const state = alarms[item.id] || {hot:false,last:0}
            if (item.c <= limit-5) state.hot = false
            if (item.c >= limit && !state.hot && (!state.last || now-state.last >= 600000 || now < state.last)) {
                warning(item.kind,item.label,item.c)
                state.hot = true
                state.last = now
            }
            states[item.id] = state
        }
        // Keep cooldown across brief runtime-suspend / resume cycles.
        if (alerts) for (const id of Object.keys(alarms)) {
            if (!states[id] && now-alarms[id].last < 600000) states[id] = alarms[id]
        }
        alarms = states
        devices = next
    }
}
