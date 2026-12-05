pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Bluetooth

// Bluetooth через BlueZ/DBus. Если BlueZ не установлен, adapter == null,
// панель показывает инструкцию по установке.
QtObject {
    id: root

    readonly property var adapter: Bluetooth.defaultAdapter
    readonly property bool available: adapter !== null
    readonly property bool enabled: adapter ? adapter.enabled : false
    readonly property bool discovering: adapter ? adapter.discovering : false

    property var devices: []

    readonly property int connectedCount: {
        let n = 0
        for (let i = 0; i < devices.length; i++)
            if (devices[i].connected)
                n++
        return n
    }

    function refresh() {
        const a = Bluetooth.defaultAdapter
        if (!a) {
            devices = []
            return
        }

        const list = a.devices.values.slice()
        list.sort((x, y) => {
            if (x.connected !== y.connected)
                return x.connected ? -1 : 1
            if (x.paired !== y.paired)
                return x.paired ? -1 : 1
            return (x.name || x.address || "").localeCompare(y.name || y.address || "")
        })
        devices = list
    }

    function setPanelOpen(open) {
        refresh()
        if (!adapter)
            return
        adapter.discovering = open
    }

    function toggle() {
        if (adapter)
            adapter.enabled = !adapter.enabled
    }

    function scan() {
        if (adapter)
            adapter.discovering = !adapter.discovering
    }

    function activate(d) {
        if (!d)
            return
        if (d.connected)
            d.disconnect()
        else if (d.paired)
            d.connect()
        else
            d.pair()
    }

    function forget(d) {
        if (d)
            d.forget()
    }

    function displayName(d) {
        if (!d)
            return ""
        return d.name !== "" ? d.name : (d.deviceName !== "" ? d.deviceName : d.address)
    }

    function stateText(d) {
        if (!d)
            return ""
        if (d.connected)
            return "connected"
        if (d.pairing)
            return "pairing…"
        if (d.paired)
            return "saved"
        return "new"
    }

    function batteryText(d) {
        if (!d || !d.batteryAvailable)
            return ""
        return Math.round(d.battery * 100) + "%"
    }

    function iconSource(d) {
        if (!d || !d.icon)
            return ""
        return Quickshell.iconPath(d.icon, true)
    }

    // ---- опрос ----------------------------------------------------
    readonly property Timer poll: Timer {
        interval: 2000
        repeat: true
        running: true
        triggeredOnStart: true
        onTriggered: root.refresh()
    }
}
