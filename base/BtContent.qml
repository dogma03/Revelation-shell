import QtQuick
import QtQuick.Layouts
import Quickshell

// Панель Bluetooth: адаптер, поиск, подключение, забывание устройств.
PanelStack {
    id: root
    panelKey: "bluetooth"
    gap: 8

    property string forgetAddr: ""

    readonly property real listH: Math.min(300, Math.max(1, Bt.devices.length) * 38)

    Component.onCompleted: Bt.setPanelOpen(true)
    Component.onDestruction: Bt.setPanelOpen(false)

    function askForget(d) {
        if (!d)
            return
        if (root.forgetAddr === d.address) {
            Bt.forget(d)
            root.forgetAddr = ""
            return
        }
        root.forgetAddr = d.address
        forgetTimer.restart()
    }

    Timer {
        id: forgetTimer
        interval: 3000
        onTriggered: root.forgetAddr = ""
    }

    // ---- шапка -----------------------------------------------------
    RowLayout {
        Layout.column: 0
        Layout.row: root.slot("header")
        Layout.fillWidth: true
        spacing: 8

        Text {
            text: WidgetPrefs.label("BLUETOOTH // УСТРОЙСТВА", "BLUETOOTH // DEVICES")
            color: Theme.accent
            font.family: Theme.mono
            font.pixelSize: Theme.fontSize
            font.letterSpacing: 2
        }

        Item { Layout.fillWidth: true }

        Rectangle {
            implicitWidth: btLabel.implicitWidth + 14
            implicitHeight: 20
            color: btHover.hovered ? Theme.line : "transparent"
            border.width: 1
            border.color: Bt.enabled ? Theme.accent : Theme.dim

            Text {
                id: btLabel
                anchors.centerIn: parent
                text: Bt.enabled ? WidgetPrefs.label("BT: вкл", "bt: on") : WidgetPrefs.label("BT: выкл", "bt: off")
                color: Bt.enabled ? Theme.accent : Theme.dim
                font.family: Theme.mono
                font.pixelSize: Theme.fontSize - 1
            }

            TapHandler {
                enabled: Bt.available
                onTapped: Bt.toggle()
            }
            HoverHandler { id: btHover; cursorShape: Qt.PointingHandCursor }
        }
    }

    // ---- BlueZ отсутствует ----------------------------------------
    Rectangle {
        Layout.column: 0
        Layout.row: root.slot("header", 1)
        Layout.fillWidth: true
        implicitHeight: missing.implicitHeight + 16
        visible: !Bt.available
        color: Theme.bg
        border.width: 1
        border.color: Theme.warn

        ColumnLayout {
            id: missing
            anchors.fill: parent
            anchors.margins: 8
            spacing: 5

            Text {
                Layout.fillWidth: true
                text: WidgetPrefs.label("BlueZ не установлен или служба выключена", "BlueZ is missing or its service is disabled")
                color: Theme.warn
                wrapMode: Text.Wrap
                font.family: Theme.mono
                font.pixelSize: Theme.fontSize - 1
            }

            Text {
                Layout.fillWidth: true
                text: "sudo pacman -S bluez bluez-utils"
                color: Theme.fg
                wrapMode: Text.Wrap
                font.family: Theme.mono
                font.pixelSize: Theme.fontSize - 2
            }

            Text {
                Layout.fillWidth: true
                text: "sudo systemctl enable --now bluetooth"
                color: Theme.fg
                wrapMode: Text.Wrap
                font.family: Theme.mono
                font.pixelSize: Theme.fontSize - 2
            }

            Text {
                Layout.fillWidth: true
                text: WidgetPrefs.label("После установки перезапусти оболочку:\nkiroshi-mode toggle", "After installation restart the shell:\nkiroshi-mode toggle")
                color: Theme.dim
                wrapMode: Text.Wrap
                font.family: Theme.mono
                font.pixelSize: Theme.fontSize - 2
                lineHeight: 1.15
            }
        }
    }

    // ---- состояние -------------------------------------------------
    RowLayout {
        Layout.column: 0
        Layout.row: root.slot("status")
        Layout.fillWidth: true
        visible: root.shown("status") && (Bt.available)
        spacing: 6

        Text {
            text: "●"
            color: !Bt.enabled ? Theme.dim
                 : Bt.connectedCount > 0 ? Theme.accent
                 : Theme.muted
            font.family: Theme.mono
            font.pixelSize: Theme.fontSize - 2
        }

        Text {
            Layout.fillWidth: true
            elide: Text.ElideRight
            text: !Bt.enabled ? WidgetPrefs.label("Bluetooth выключен", "Bluetooth is off")
                : Bt.connectedCount > 0 ? WidgetPrefs.label("подключено: ", "Connected: ") + Bt.connectedCount
                : WidgetPrefs.label("нет подключённых устройств", "No connected devices")
            color: Bt.enabled ? Theme.fg : Theme.dim
            font.family: Theme.mono
            font.pixelSize: Theme.fontSize - 1
        }

        Rectangle {
            visible: Bt.available && Bt.enabled
            implicitWidth: scanLabel.implicitWidth + 14
            implicitHeight: 20
            color: scanHover.hovered ? Theme.line : "transparent"
            border.width: 1
            border.color: Bt.discovering ? Theme.warn : Theme.line

            Text {
                id: scanLabel
                anchors.centerIn: parent
                text: Bt.discovering ? WidgetPrefs.label("стоп", "stop") : WidgetPrefs.label("поиск", "scan")
                color: Bt.discovering ? Theme.warn : (scanHover.hovered ? Theme.fg : Theme.muted)
                font.family: Theme.mono
                font.pixelSize: Theme.fontSize - 1
            }

            TapHandler { onTapped: Bt.scan() }
            HoverHandler { id: scanHover; cursorShape: Qt.PointingHandCursor }
        }
    }

    Rectangle {
        Layout.column: 0
        Layout.row: root.slot("status", 1)
        Layout.fillWidth: true
        Layout.preferredHeight: 1
        visible: root.shown("status") && (Bt.available)
        color: Theme.line
    }

    // ---- список устройств -----------------------------------------
    ListView {
        Layout.column: 0
        Layout.row: root.slot("list")
        id: list

        Layout.fillWidth: true
        Layout.preferredHeight: root.listH
        implicitHeight: root.listH
        visible: root.shown("list") && (Bt.available && Bt.enabled && Bt.devices.length > 0)
        clip: true
        model: Bt.devices
        boundsBehavior: Flickable.StopAtBounds

        delegate: Rectangle {
            id: row

            required property var modelData

            readonly property string iconSrc: Bt.iconSource(row.modelData)

            width: list.width
            height: 38
            color: rowHover.hovered ? Qt.rgba(0.31, 0.64, 0.68, 0.10) : "transparent"

            MouseArea {
                anchors.fill: parent
                anchors.rightMargin: row.modelData.paired ? 42 : 0
                onClicked: Bt.activate(row.modelData)
            }

            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: 6
                anchors.rightMargin: 6
                spacing: 8

                Item {
                    Layout.preferredWidth: 18
                    Layout.preferredHeight: 18
                    Layout.alignment: Qt.AlignVCenter

                    Image {
                        anchors.fill: parent
                        visible: row.iconSrc !== ""
                        fillMode: Image.PreserveAspectFit
                        source: row.iconSrc
                    }

                    Text {
                        anchors.centerIn: parent
                        visible: row.iconSrc === ""
                        text: "\uf293"
                        color: row.modelData.connected ? Theme.accent : Theme.muted
                        font.family: Theme.mono
                        font.pixelSize: Theme.fontSize
                    }
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 0

                    Text {
                        Layout.fillWidth: true
                        text: Bt.displayName(row.modelData)
                        elide: Text.ElideRight
                        color: row.modelData.connected ? Theme.accent : Theme.fg
                        font.family: Theme.mono
                        font.pixelSize: Theme.fontSize - 1
                    }

                    Text {
                        Layout.fillWidth: true
                        text: row.modelData.address
                        color: Theme.dim
                        elide: Text.ElideRight
                        font.family: Theme.mono
                        font.pixelSize: Theme.fontSize - 3
                    }
                }

                Text {
                    text: Bt.batteryText(row.modelData)
                    visible: text !== ""
                    color: Theme.muted
                    font.family: Theme.mono
                    font.pixelSize: Theme.fontSize - 2
                }

                Text {
                    text: Bt.stateText(row.modelData)
                    color: row.modelData.connected ? Theme.accent
                         : row.modelData.pairing ? Theme.warn
                         : Theme.dim
                    font.family: Theme.mono
                    font.pixelSize: Theme.fontSize - 2
                }
            }

            // забыть устройство: два клика
            Text {
                anchors.right: parent.right
                anchors.rightMargin: 8
                anchors.verticalCenter: parent.verticalCenter
                visible: row.modelData.paired
                text: root.forgetAddr === row.modelData.address ? WidgetPrefs.label("точно?", "sure?") : "×"
                color: root.forgetAddr === row.modelData.address ? Theme.alert : Theme.dim
                font.family: Theme.mono
                font.pixelSize: root.forgetAddr === row.modelData.address
                    ? Theme.fontSize - 2 : Theme.fontSize + 1

                TapHandler { onTapped: root.askForget(row.modelData) }
                HoverHandler { cursorShape: Qt.PointingHandCursor }
            }

            HoverHandler { id: rowHover; cursorShape: Qt.PointingHandCursor }
        }
    }

    Text {
        Layout.column: 0
        Layout.row: root.slot("list", 1)
        Layout.fillWidth: true
        Layout.preferredHeight: 36
        visible: root.shown("list") && (Bt.available && Bt.enabled && Bt.devices.length === 0)
        text: Bt.discovering ? WidgetPrefs.label("— поиск устройств… —", "— Searching for devices… —") : WidgetPrefs.label("— устройств нет —", "— No devices —")
        color: Theme.dim
        font.family: Theme.mono
        font.pixelSize: Theme.fontSize - 1
        horizontalAlignment: Text.AlignHCenter
        verticalAlignment: Text.AlignVCenter
    }

    Rectangle {
        Layout.column: 0
        Layout.row: root.slot("footer")
        Layout.fillWidth: true
        Layout.preferredHeight: 1
        visible: root.shown("footer") && (Bt.available)
        color: Theme.line
    }

    // ---- подвал ----------------------------------------------------
    RowLayout {
        Layout.column: 0
        Layout.row: root.slot("footer", 1)
        visible: root.shown("footer")
        Layout.fillWidth: true
        spacing: 8

        Text {
            text: WidgetPrefs.label("клик: подключить / отключить   ·   ×: забыть", "Click to connect or disconnect · × to forget")
            color: Theme.dim
            font.family: Theme.mono
            font.pixelSize: Theme.fontSize - 2
        }

        Item { Layout.fillWidth: true }

        Text {
            text: "esc"
            color: Theme.dim
            font.family: Theme.mono
            font.pixelSize: Theme.fontSize - 2
        }
    }
}
