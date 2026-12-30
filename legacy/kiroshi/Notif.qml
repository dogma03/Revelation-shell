pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Services.Notifications

// Уведомления: собственный DBus-сервер org.freedesktop.Notifications,
// всплывающие тосты и история. DND оставляет уведомления только в истории.
QtObject {
    id: root

    property bool dnd: false
    property var history: []       // снимки: { app, summary, body, urgency, time, read }
    property var toasts: []        // живые Notification: { n }

    readonly property int historyMax: Theme.notifHistoryMax

    readonly property int unread: {
        let n = 0
        for (let i = 0; i < history.length; i++)
            if (!history[i].read)
                n++
        return n
    }

    readonly property NotificationServer server: NotificationServer {
        keepOnReload: true
        actionsSupported: true
        imageSupported: true

        onNotification: notification => root.handle(notification)
    }

    // ---- приём ----------------------------------------------------
    function handle(n) {
        if (!n)
            return

        // без tracked сервер выбросит уведомление сразу после сигнала
        n.tracked = true

        const entry = {
            app: n.appName || "system",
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

        if (dnd) {
            n.expire()
            return
        }

        const t = toasts.slice()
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
        return n && n.appName ? n.appName : "system"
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
        history = []
    }

    function timeText(ms) {
        return Qt.formatTime(new Date(ms), "hh:mm")
    }
}
