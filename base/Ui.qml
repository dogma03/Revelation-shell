pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Hyprland

// Общее состояние окон оболочки: открыт лаунчер / панель.
// Одно и то же время открыто не больше одного окна.
QtObject {
    id: ui

    property var mediaScreen: null
    property real mediaX: 0
    property bool launcherOpen: false
    property bool sysOpen: false
    property bool calendarOpen: false
    property bool batteryOpen: false
    property bool powerOpen: false
    property var wallpaperOrigin: null
    property bool wallpaperOpen: false
    property bool notifyOpen: false
    property bool wifiOpen: false
    property bool btOpen: false
    property var panelOrigin: null

    // монитор, который сейчас в фокусе (там и показываем попапы)
    readonly property var focusedScreen: {
        const list = Quickshell.screens
        for (let i = 0; i < list.length; i++) {
            const mon = Hyprland.monitorFor(list[i])
            if (mon && mon.focused)
                return list[i]
        }
        return list.length > 0 ? list[0] : null
    }

    function closeAll() {
        mediaScreen = null
        launcherOpen = false
        sysOpen = false
        calendarOpen = false
        powerOpen = false
        batteryOpen = false
        wallpaperOpen = false
        notifyOpen = false
        wifiOpen = false
        btOpen = false
        panelOrigin = null
        audioOpen = false
    }

    function toggleLauncher() {
        if (launcherOpen) {
            launcherOpen = false
            return
        }
        closeAll()
        launcherOpen = true
    }

    function toggleSys(origin) {
        if (sysOpen && (!origin || origin === panelOrigin)) {
            sysOpen = false
            panelOrigin = null
            return
        }
        closeAll()
        panelOrigin = origin || null
        sysOpen = true
    }

    function toggleCalendar(origin) {
        if (calendarOpen && (!origin || origin === panelOrigin)) {
            calendarOpen = false
            panelOrigin = null
            return
        }
        closeAll()
        panelOrigin = origin || null
        calendarOpen = true
    }

    property bool audioOpen: false
    property var audioScreen: null
    function toggleAudio(origin) {
        const open = !audioOpen || origin !== audioScreen
        closeAll()
        audioScreen = origin
        audioOpen = open
    }

    function toggleBattery(origin) {
        const open = !batteryOpen || origin !== panelOrigin
        closeAll()
        if (open) {
            panelOrigin = origin
            batteryOpen = true
        }
    }

    function togglePower(origin) {
        if (powerOpen && (!origin || origin === panelOrigin)) {
            powerOpen = false
            panelOrigin = null
            return
        }
        closeAll()
        panelOrigin = origin || null
        powerOpen = true
    }

    function toggleWallpaper(origin) {
        if (wallpaperOpen) {
            wallpaperOpen = false
            return
        }
        closeAll()
        wallpaperOrigin = origin || null
        wallpaperOpen = true
    }

    function toggleNotify(origin) {
        if (notifyOpen && (!origin || origin === panelOrigin)) {
            notifyOpen = false
            panelOrigin = null
            return
        }
        closeAll()
        panelOrigin = origin || null
        notifyOpen = true
        Notif.markAllRead()
    }

    function toggleWifi(origin) {
        if (wifiOpen && (!origin || origin === panelOrigin)) {
            wifiOpen = false
            panelOrigin = null
            return
        }
        closeAll()
        panelOrigin = origin || null
        wifiOpen = true
    }

    function toggleBt(origin) {
        if (btOpen && (!origin || origin === panelOrigin)) {
            btOpen = false
            panelOrigin = null
            return
        }
        closeAll()
        panelOrigin = origin || null
        btOpen = true
    }
}
