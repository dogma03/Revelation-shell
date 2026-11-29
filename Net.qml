pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Networking
import Quickshell.Io

// Wi-Fi через нативный NetworkManager-бэкенд Quickshell.
// Список сетей обновляется опросом: ObjectModel надёжнее читать целиком.
QtObject {
    id: root

    property var wifi: null
    property var networks: []
    property string pending: ""     // SSID, к которому подключаемся
    property string error: ""
    property bool panelOpen: false

    readonly property bool available: wifi !== null
    readonly property bool enabled: Networking.wifiEnabled
    readonly property bool connected: connectedNetwork !== null
    readonly property string connectedName: connectedNetwork ? connectedNetwork.name : ""
    readonly property int signalPct: connectedNetwork
        ? Math.round(connectedNetwork.signalStrength * 100)
        : 0

    readonly property var connectedNetwork: {
        for (let i = 0; i < networks.length; i++)
            if (networks[i].connected)
                return networks[i]
        return null
    }

    function refresh() {
        const devs = Networking.devices.values
        let w = null
        for (let i = 0; i < devs.length; i++) {
            if (devs[i].type === DeviceType.Wifi) {
                w = devs[i]
                break
            }
        }
        wifi = w

        if (!w) {
            networks = []
            return
        }

        const list = w.networks.values.filter(n => n.name !== "")
        list.sort((a, b) => {
            if (a.connected !== b.connected)
                return a.connected ? -1 : 1
            if (a.known !== b.known)
                return a.known ? -1 : 1
            if (b.signalStrength !== a.signalStrength)
                return b.signalStrength - a.signalStrength
            return (a.name || "").localeCompare(b.name || "")
        })
        networks = list

        if (pending !== "") {
            const p = list.find(n => n.name === pending)
            if (p && p.connected) {
                pending = ""
                error = ""
            }
        }
    }

    function setPanelOpen(open) {
        panelOpen = open
        if (wifi)
            wifi.scannerEnabled = open
        if (open) {
            error = ""
            refresh()
            rescan()
        }
    }

    function rescan() {
        if (!wifi)
            return
        wifi.scannerEnabled = true
        if (!scanProc.running)
            scanProc.running = true
        refreshTimer.restart()
    }

    function toggleRadio() {
        Networking.wifiEnabled = !Networking.wifiEnabled
        refreshTimer.restart()
    }

    function isOpen(n) {
        return n && (n.security === WifiSecurityType.Open || n.security === WifiSecurityType.Owe)
    }

    function needsPsk(n) {
        return n && !n.known && !isOpen(n)
    }

    function connect(n) {
        if (!n || n.connected)
            return
        error = ""
        pending = n.name
        n.connect()
    }

    function connectPsk(n, psk) {
        if (!n || psk === "")
            return
        error = ""
        pending = n.name
        n.connectWithPsk(psk)
    }

    function disconnect(n) {
        if (!n)
            return
        pending = ""
        n.disconnect()
        refreshTimer.restart()
    }

    function securityLabel(n) {
        if (!n)
            return ""
        switch (n.security) {
        case WifiSecurityType.Open: return "open"
        case WifiSecurityType.Owe: return "owe"
        case WifiSecurityType.Wpa3SuiteB192: return "wpa3"
        case WifiSecurityType.Sae: return "wpa3"
        case WifiSecurityType.Wpa2Psk: return "wpa2"
        case WifiSecurityType.WpaPsk: return "wpa"
        case WifiSecurityType.Wpa2Eap: return "eap"
        case WifiSecurityType.WpaEap: return "eap"
        case WifiSecurityType.StaticWep: return "wep"
        case WifiSecurityType.DynamicWep: return "wep"
        default: return "?"
        }
    }

    // ---- опрос ----------------------------------------------------
    readonly property Timer poll: Timer {
        interval: 2000
        repeat: true
        running: true
        triggeredOnStart: true
        onTriggered: root.refresh()
    }

    readonly property Timer refreshTimer: Timer {
        interval: 2500
        onTriggered: root.refresh()
    }

    readonly property Timer pendingTimer: Timer {
        interval: 15000
        running: root.pending !== ""
        onTriggered: {
            if (root.pending !== "") {
                root.error = "не удалось подключиться: " + root.pending
                root.pending = ""
            }
        }
    }

    readonly property Process scanProc: Process {
        command: ["nmcli", "device", "wifi", "rescan"]
        onRunningChanged: {
            if (!running)
                root.refreshTimer.restart()
        }
    }
}
