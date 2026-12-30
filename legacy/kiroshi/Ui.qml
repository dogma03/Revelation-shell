pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Hyprland

// Общее состояние окон оболочки: открыт лаунчер / панель.
// Одно и то же время открыто не больше одного окна.
QtObject {
    id: ui

    property bool launcherOpen: false
    property bool sysOpen: false
    property bool calendarOpen: false
    property bool powerOpen: false
    property bool wallpaperOpen: false
    property bool notifyOpen: false
    property bool wifiOpen: false
    property bool btOpen: false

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
        launcherOpen = false
        sysOpen = false
        calendarOpen = false
        powerOpen = false
        wallpaperOpen = false
        notifyOpen = false
        wifiOpen = false
        btOpen = false
    }

    function toggleLauncher() {
        if (launcherOpen) {
            launcherOpen = false
            return
        }
        closeAll()
        launcherOpen = true
    }

    function toggleSys() {
        if (sysOpen) {
            sysOpen = false
            return
        }
        closeAll()
        sysOpen = true
    }

    function toggleCalendar() {
        if (calendarOpen) {
            calendarOpen = false
            return
        }
        closeAll()
        calendarOpen = true
    }

    function togglePower() {
        if (powerOpen) {
            powerOpen = false
            return
        }
        closeAll()
        powerOpen = true
    }

    function toggleWallpaper() {
        if (wallpaperOpen) {
            wallpaperOpen = false
            return
        }
        closeAll()
        wallpaperOpen = true
    }

    function toggleNotify() {
        if (notifyOpen) {
            notifyOpen = false
            return
        }
        closeAll()
        notifyOpen = true
        Notif.markAllRead()
    }

    function toggleWifi() {
        if (wifiOpen) {
            wifiOpen = false
            return
        }
        closeAll()
        wifiOpen = true
    }

    function toggleBt() {
        if (btOpen) {
            btOpen = false
            return
        }
        closeAll()
        btOpen = true
    }
}
