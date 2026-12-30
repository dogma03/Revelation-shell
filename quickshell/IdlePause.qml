pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Wayland
import Quickshell.Services.Mpris

// A single, session-only reason for inhibiting idle on all outputs.
// Manual locking and before-sleep locking do not depend on this object.
QtObject {
    id: pause
    property var session: null
    property double now: Date.now()
    readonly property bool active: session !== null && !WidgetPrefs.preventIdle
        && matches(session, now, session.app ? ToplevelManager.toplevels.values : [],
                   session.bus ? Mpris.players.values : [])
    function matches(rule, time, windows, players) {
        if (rule.until) return rule.until > time
        if (rule.app) return windows.some(w => w.appId === rule.app)
        return players.some(p => p.dbusName === rule.bus && p.isPlaying && p.uniqueId === rule.track)
    }
    onActiveChanged: if (!active && session) {
        // Don't mutate the source of the binding while evaluating active.
        // A new rule may replace this one before the next event-loop turn.
        const expired = session
        Qt.callLater(() => { if (session === expired) session = null })
    }
    readonly property Timer clock: Timer {
        running: pause.active && !!pause.session?.until
        repeat: true
        interval: Math.max(100, Math.min(15000, (pause.session?.until || 0) - pause.now))
        onTriggered: pause.now = Date.now()
    }
    readonly property string label: !active ? "" : session.until
        ? Math.ceil((session.until-now)/60000) + WidgetPrefs.label(" мин", " min")
        : session.app ? (WidgetPrefs.presenting ? WidgetPrefs.label("приложение", "application") : session.app)
        : WidgetPrefs.label("до конца воспроизведения", "until playback ends")

    function start(rule) {
        if (rule === "stop") {
            session = null
            return "ok"
        }
        if (WidgetPrefs.preventIdle) return "permanent"
        if (rule === "15" || rule === "60") {
            now = Date.now()
            session = {until: now + Number(rule)*60000}
        } else if (rule === "media" || rule.startsWith("media:")) {
            const name = rule.slice(6)
            const p = Mpris.players.values.find(player => player.isPlaying && (!name || player.dbusName === name))
            if (!p) return "no-player"
            session = {bus:p.dbusName, track:p.uniqueId}
        } else if (rule.startsWith("app:")) {
            const id = rule.slice(4)
            if (!id || !ToplevelManager.toplevels.values.some(w => w.appId === id)) return "no-app"
            session = {app:id}
        } else return "invalid"
        return "ok"
    }
}
