pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Wayland
import Quickshell.Io
import Quickshell.Services.Notifications

// Уведомления: собственный DBus-сервер org.freedesktop.Notifications,
// всплывающие тосты и история. DND оставляет уведомления только в истории.
QtObject {
    id: root

    readonly property NotificationRules rules: NotificationRules {}
    property bool dnd: false
    property var history: []       // снимки: { app, summary, body, urgency, time, read }
    property var toasts: []        // живые Notification: { n }
    property var hoveredToasts: [] // уведомления, на которые наведён курсор на любом экране
    signal toastShown(string token)

    readonly property int historyLifetimeMs: 15 * 60 * 1000
    readonly property Timer historyExpiry: Timer {
        onTriggered: root.updateHistoryExpiry()
    }
    onHistoryChanged: updateHistoryExpiry()

    function updateHistoryExpiry() {
        if (!history.length) {
            historyExpiry.stop()
            return
        }
        const cutoff = Date.now() - historyLifetimeMs
        const oldest = Math.min(...history.map(entry => entry.time))
        if (oldest <= cutoff) {
            history = history.filter(entry => entry.time > cutoff)
            return
        }
        historyExpiry.interval = Math.min(oldest - cutoff, historyLifetimeMs)
        historyExpiry.restart()
    }

    readonly property Timer overflowTimer: Timer {
        interval: 60 * 1000
        repeat: true
        running: root.history.length > 15
        onTriggered: root.history = root.history.slice(0, -1)
    }

    readonly property int historyMax: Theme.notifHistoryMax

    readonly property int unread: {
        let n = 0
        for (let i = 0; i < history.length; i++)
            if (!history[i].read)
                n++
        return n
    }

    readonly property bool privateMode: WidgetPrefs.presenting
    onPrivateModeChanged: if (privateMode) {
        toastSound.running = false
        for (const entry of toasts.slice()) expire(entry.n)
    }
    readonly property Process toastSound: Process {
        command: ["pw-play", "--volume", String(Theme.toastSoundVolume),
                  "/usr/share/sounds/freedesktop/stereo/message.oga"]
    }

    readonly property NotificationServer server: NotificationServer {
        keepOnReload: true
        actionsSupported: true
        imageSupported: true

        onNotification: notification => root.handle(notification)
    }

    // ---- приём ----------------------------------------------------
    // Match desktop IDs and the human-readable names used by SNI and notifications.
    function appToken(value) {
        return String(value || "").toLowerCase().replace(/\.desktop$/, "")
            .replace(/^org\.telegram$/, "telegram").replace(/[^a-z0-9\u0080-\uffff]/g, "")
            .replace(/^telegramdesktop$/, "telegram")
    }

    function desktopEntryFor(id, title) {
        return (id && DesktopEntries.heuristicLookup(id))
                   || (title && DesktopEntries.heuristicLookup(title))
    }

    function muteKeys(id, title) {
        const entry = desktopEntryFor(id, title)
        const tokens = [id, title, entry?.id, entry?.name].map(appToken).filter(Boolean)
        return [...new Set(tokens)].map(token => "tray:" + token)
    }

    function handle(n) {
        if (!n)
            return

        // без tracked сервер выбросит уведомление сразу после сигнала
        n.tracked = true

        const key = rules.keyFor(n)
        const mode = rules.modeFor(key)
        const entry = {
            appKey: key,
            app: n.appName || "",
            summary: n.summary || "",
            body: n.body || "",
            urgency: n.urgency,
            appIcon: n.appIcon || "",
            time: Date.now(),
            read: false
        }

        const h = history.slice()
        h.unshift(entry)
        history = h.slice(0, historyMax)

        if (privateMode || dnd || mode === "history" || muteKeys(n.desktopEntry, n.appName).some(k => rules.modeFor(k) === "history")) {
            n.expire()
            return
        }

        const t = toasts.slice()
        if (!n.lastGeneration) toastShown(appToken(n.desktopEntry || n.appName))
        if (mode === "sound" && !n.lastGeneration && !n.hints["suppress-sound"] && Theme.toastSoundVolume > 0)
            toastSound.running = true
        t.unshift({ n: n, time: Date.now() })
        toasts = t

        // лишние тосты убираем, но в истории они остаются
        if (toasts.length > Theme.toastMax) {
            const dropped = toasts[toasts.length - 1]
            toasts = toasts.slice(0, Theme.toastMax)
            if (dropped && dropped.n && dropped.n.tracked)
                dropped.n.expire()
        }

        n.closed.connect(function(reason) {
            root.removeToast(n)
        })
    }

    // ---- тосты ----------------------------------------------------
    function removeToast(n) {
        toasts = toasts.filter(t => t.n !== n)
        hoveredToasts = hoveredToasts.filter(item => item.n !== n)
    }

    function setToastHovered(n, screenName, hovered) {
        const key = screenName || ""
        let current = hoveredToasts.filter(item => item.n !== n || item.screen !== key)
        if (hovered)
            current.push({ n: n, screen: key })
        hoveredToasts = current
    }

    function isToastHovered(n) {
        return hoveredToasts.some(item => item.n === n)
    }

    function dismiss(n) {
        if (!n)
            return
        removeToast(n)
        if (n.tracked)
            n.dismiss()
    }

    function expire(n) {
        if (!n)
            return
        removeToast(n)
        if (n.tracked)
            n.expire()
    }

    function timeoutMs(n) {
        if (!n)
            return 0
        if (n.urgency === NotificationUrgency.Critical)
            return 0
        if (n.expireTimeout === 0)
            return 0
        // expireTimeout приходит в миллисекундах (DBus spec), -1 = по умолчанию
        if (n.expireTimeout > 0)
            return Math.max(1500, Math.min(n.expireTimeout, 30000))
        return Theme.toastTimeout * 1000
    }

    function appLabel(n) {
        return n && n.appName ? n.appName : WidgetPrefs.label("Система", "System")
    }

    function iconSource(n) {
        if (!n || !n.appIcon)
            return ""
        if (n.appIcon.charAt(0) === "/")
            return "file://" + n.appIcon
        return Quickshell.iconPath(n.appIcon, true)
    }

    function hasActions(n) {
        return n && n.actions && n.actions.length > 0
    }

    function openSender(n) {
        if (!n || !n.tracked)
            return
        const action = n.actions.find(a => a.identifier === "default")
        if (action) {
            invoke(n, action)
            return
        }

        const entry = desktopEntryFor(n.desktopEntry, n.appName)
        const sender = appToken(entry?.id || n.desktopEntry || n.appName)
        if (!sender)
            return
        const window = ToplevelManager.toplevels.values.find(w => appToken(w.appId) === sender)
        if (window)
            window.activate()
        else if (entry)
            entry.execute()
        else
            return

        if (!n.resident)
            dismiss(n)
    }

    function invoke(n, action) {
        if (!n || !action)
            return
        action.invoke()
        if (!n.resident)
            dismiss(n)
    }

    // ---- история --------------------------------------------------
    function markAllRead() {
        if (history.length === 0)
            return
        const h = history.slice()
        for (let i = 0; i < h.length; i++)
            h[i].read = true
        history = h
    }

    function removeHistory(index) {
        if (index < 0 || index >= history.length)
            return
        const h = history.slice()
        h.splice(index, 1)
        history = h
    }

    function clearHistory() {
        const t = toasts.slice()
        for (let i = 0; i < t.length; i++)
            if (t[i].n && t[i].n.tracked)
                t[i].n.dismiss()
        toasts = []
        hoveredToasts = []
        history = []
    }

    function timeText(ms) {
        return Qt.formatTime(new Date(ms), "hh:mm")
    }
}
