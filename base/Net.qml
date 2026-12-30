pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Networking
import Quickshell.Io

// Wi-Fi через нативный NetworkManager-бэкенд Quickshell.
QtObject {
    id: root

    readonly property var wifi: Networking.devices.values.find(d => d.type === DeviceType.Wifi) ?? null
    readonly property var visibleNetworks: wifi ? wifi.networks.values : []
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
        return visibleNetworks.find(n => n.connected && n.name !== "") ?? null
    }

    readonly property var networks: {
        if (!panelOpen)
            return []
        const list = visibleNetworks.filter(n => n.name !== "")
        list.sort((a, b) => {
            if (a.connected !== b.connected)
                return a.connected ? -1 : 1
            if (a.known !== b.known)
                return a.known ? -1 : 1
            if (b.signalStrength !== a.signalStrength)
                return b.signalStrength - a.signalStrength
            return (a.name || "").localeCompare(b.name || "")
        })
        return list
    }

    onConnectedNameChanged: {
        if (pending !== "" && pending === connectedName) {
            pending = ""
            error = ""
        }
    }

    onWifiChanged: {
        if (wifi && panelOpen)
            wifi.scannerEnabled = true
    }

    function setPanelOpen(open) {
        panelOpen = open
        if (wifi)
            wifi.scannerEnabled = open
        if (open) {
            error = ""
            rescan()
        }
    }

    function rescan() {
        if (!wifi)
            return
        if (!scanProc.running)
            scanProc.running = true
    }

    function toggleRadio() {
        Networking.wifiEnabled = !Networking.wifiEnabled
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
    }

    function securityLabel(n) {
        if (!n)
            return ""
        switch (n.security) {
        case WifiSecurityType.Open: return WidgetPrefs.label("открытая", "open")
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

    readonly property Timer pendingTimer: Timer {
        interval: 15000
        running: root.pending !== ""
        onTriggered: {
            if (root.pending !== "") {
                root.error = WidgetPrefs.label("не удалось подключиться: ", "Could not connect: ") + root.pending
                root.pending = ""
            }
        }
    }

    readonly property Process scanProc: Process {
        command: ["nmcli", "device", "wifi", "rescan"]
    }
}
