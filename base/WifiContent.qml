import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Networking

// Панель Wi-Fi: список сетей, подключение, пароль, переключение радио.
PanelStack {
    id: root
    panelKey: "wifi"
    gap: 8

    property var pskTarget: null
    property string pskText: ""

    readonly property real listH: Math.min(300, Math.max(1, Net.networks.length) * 34)

    Component.onCompleted: Net.setPanelOpen(true)
    Component.onDestruction: Net.setPanelOpen(false)

    onPskTargetChanged: {
        if (pskTarget) {
            pskText = ""
            pskFocus.restart()
        }
    }

    Timer {
        id: pskFocus
        interval: 30
        onTriggered: pskInput.forceActiveFocus()
    }

    function activate(n) {
        if (!n)
            return
        if (n.connected) {
            Net.disconnect(n)
            return
        }
        if (Net.needsPsk(n)) {
            root.pskTarget = n
            root.pskText = ""
            return
        }
        Net.connect(n)
    }

    function submitPsk() {
        if (root.pskTarget && root.pskText !== "")
            Net.connectPsk(root.pskTarget, root.pskText)
        root.pskTarget = null
        root.pskText = ""
    }

    function cancelPsk() {
        root.pskTarget = null
        root.pskText = ""
    }

    // ---- шапка -----------------------------------------------------
    RowLayout {
        Layout.column: 0
        Layout.row: root.slot("header")
        Layout.fillWidth: true
        spacing: 8

        Text {
            text: WidgetPrefs.label("СЕТЬ // WI-FI", "NETWORK // WIFI")
            color: Theme.accent
            font.family: Theme.mono
            font.pixelSize: Theme.fontSize
            font.letterSpacing: 2
        }

        Item { Layout.fillWidth: true }

        Rectangle {
            implicitWidth: radioLabel.implicitWidth + 14
            implicitHeight: 20
            color: radioHover.hovered ? Theme.line : "transparent"
            border.width: 1
            border.color: Net.enabled ? Theme.accent : Theme.dim

            Text {
                id: radioLabel
                anchors.centerIn: parent
                text: Net.enabled ? WidgetPrefs.label("Wi-Fi: вкл", "wifi: on") : WidgetPrefs.label("Wi-Fi: выкл", "wifi: off")
                color: Net.enabled ? Theme.accent : Theme.dim
                font.family: Theme.mono
                font.pixelSize: Theme.fontSize - 1
            }

            TapHandler {
                enabled: Net.available
                onTapped: Net.toggleRadio()
            }
            HoverHandler { id: radioHover; cursorShape: Qt.PointingHandCursor }
        }
    }

    // ---- состояние -------------------------------------------------
    RowLayout {
        Layout.column: 0
        Layout.row: root.slot("status")
        visible: root.shown("status")
        Layout.fillWidth: true
        spacing: 6

        Text {
            text: "●"
            color: !Net.available ? Theme.dim
                 : !Net.enabled ? Theme.dim
                 : Net.connected ? Theme.accent
                 : Theme.muted
            font.family: Theme.mono
            font.pixelSize: Theme.fontSize - 2
        }

        Text {
            Layout.fillWidth: true
            elide: Text.ElideRight
            text: !Net.available ? WidgetPrefs.label("адаптер не найден", "No adapter found")
                : !Net.enabled ? WidgetPrefs.label("Wi-Fi выключен", "Wi-Fi is off")
                : Net.connected ? Net.connectedName + "  ·  " + Net.signalPct + "%"
                : WidgetPrefs.label("не подключено", "Disconnected")
            color: !Net.available || !Net.enabled ? Theme.dim : Theme.fg
            font.family: Theme.mono
            font.pixelSize: Theme.fontSize - 1
        }

        Rectangle {
            visible: Net.available && Net.enabled
            implicitWidth: scanLabel.implicitWidth + 14
            implicitHeight: 20
            color: scanHover.hovered ? Theme.line : "transparent"
            border.width: 1
            border.color: Theme.line

            Text {
                id: scanLabel
                anchors.centerIn: parent
                text: WidgetPrefs.label("поиск", "scan")
                color: scanHover.hovered ? Theme.fg : Theme.muted
                font.family: Theme.mono
                font.pixelSize: Theme.fontSize - 1
            }

            TapHandler { onTapped: Net.rescan() }
            HoverHandler { id: scanHover; cursorShape: Qt.PointingHandCursor }
        }
    }

    Rectangle { Layout.column: 0; Layout.row: root.slot("status", 1); visible: root.shown("status"); Layout.fillWidth: true; Layout.preferredHeight: 1; color: Theme.line }

    // ---- список сетей ---------------------------------------------
    ListView {
        Layout.column: 0
        Layout.row: root.slot("list")
        id: list

        Layout.fillWidth: true
        Layout.preferredHeight: root.listH
        implicitHeight: root.listH
        visible: root.shown("list") && Net.available && Net.enabled && Net.networks.length > 0
        clip: true
        model: Net.networks
        boundsBehavior: Flickable.StopAtBounds

        delegate: Rectangle {
            id: row

            required property var modelData

            width: list.width
            height: 34
            color: rowHover.hovered ? Qt.rgba(0.31, 0.64, 0.68, 0.10) : "transparent"

            MouseArea {
                anchors.fill: parent
                onClicked: root.activate(row.modelData)
            }

            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: 6
                anchors.rightMargin: 6
                spacing: 8

                // четыре полоски сигнала
                Item {
                    Layout.preferredWidth: 14
                    Layout.preferredHeight: 12
                    Layout.alignment: Qt.AlignVCenter

                    Repeater {
                        model: 4
                        delegate: Rectangle {
                            required property int index
                            x: index * 4
                            width: 2
                            height: 3 + index * 3
                            anchors.bottom: parent.bottom
                            color: (row.modelData.signalStrength * 100) >= (index + 1) * 25
                                 ? ((row.modelData.signalStrength * 100) < 40 ? Theme.warn : Theme.accent)
                                 : Theme.dim
                        }
                    }
                }

                Text {
                    Layout.fillWidth: true
                    text: row.modelData.name
                    elide: Text.ElideRight
                    color: row.modelData.connected ? Theme.accent : Theme.fg
                    font.family: Theme.mono
                    font.pixelSize: Theme.fontSize - 1
                }

                Text {
                    visible: row.modelData.known && !row.modelData.connected
                    text: WidgetPrefs.label("сохранено", "saved")
                    color: Theme.dim
                    font.family: Theme.mono
                    font.pixelSize: Theme.fontSize - 2
                }

                Text {
                    text: Net.securityLabel(row.modelData)
                    color: Theme.dim
                    font.family: Theme.mono
                    font.pixelSize: Theme.fontSize - 2
                }

                Text {
                    visible: row.modelData.connected
                    text: "●"
                    color: Theme.accent
                    font.family: Theme.mono
                    font.pixelSize: Theme.fontSize - 2
                }

                Text {
                    visible: Net.pending === row.modelData.name
                    text: "…"
                    color: Theme.warn
                    font.family: Theme.mono
                    font.pixelSize: Theme.fontSize - 1
                }
            }

            HoverHandler { id: rowHover; cursorShape: Qt.PointingHandCursor }
        }
    }

    Text {
        Layout.column: 0
        Layout.row: root.slot("list", 1)
        Layout.fillWidth: true
        Layout.preferredHeight: 40
        visible: root.shown("list") && (Net.available && Net.enabled && Net.networks.length === 0)
        text: WidgetPrefs.label("— сети не найдены —", "— No networks found —")
        color: Theme.dim
        font.family: Theme.mono
        font.pixelSize: Theme.fontSize - 1
        horizontalAlignment: Text.AlignHCenter
        verticalAlignment: Text.AlignVCenter
    }

    // ---- пароль ----------------------------------------------------
    Rectangle {
        Layout.column: 0
        Layout.row: root.slot("list", 2)
        Layout.fillWidth: true
        implicitHeight: 32
        visible: root.shown("list") && (root.pskTarget !== null)
        color: Theme.bg
        border.width: 1
        border.color: Theme.warn

        RowLayout {
            anchors.fill: parent
            anchors.leftMargin: 6
            anchors.rightMargin: 6
            spacing: 6

            Text {
                text: WidgetPrefs.label("Пароль", "Password") + (root.pskTarget ? " · " + root.pskTarget.name : "")
                color: Theme.warn
                elide: Text.ElideRight
                Layout.maximumWidth: 150
                font.family: Theme.mono
                font.pixelSize: Theme.fontSize - 2
            }

            TextInput {
                id: pskInput

                Layout.fillWidth: true
                Layout.preferredHeight: 22
                verticalAlignment: TextInput.AlignVCenter
                color: Theme.fg
                font.family: Theme.mono
                font.pixelSize: Theme.fontSize - 1
                selectionColor: Theme.accent
                selectedTextColor: Theme.bg
                echoMode: TextInput.Password
                clip: true
                focus: root.pskTarget !== null
                text: root.pskText
                onTextChanged: root.pskText = text
                onAccepted: root.submitPsk()

                Keys.onEscapePressed: event => {
                    root.cancelPsk()
                    event.accepted = true
                }
            }

            Text {
                text: WidgetPrefs.label("подключить", "connect")
                color: pskHover.hovered ? Theme.fg : Theme.accent
                font.family: Theme.mono
                font.pixelSize: Theme.fontSize - 2

                TapHandler { onTapped: root.submitPsk() }
                HoverHandler { id: pskHover; cursorShape: Qt.PointingHandCursor }
            }
        }
    }

    Text {
        Layout.column: 0
        Layout.row: root.slot("header", 1)
        Layout.fillWidth: true
        visible: Net.error !== ""
        text: Net.error
        color: Theme.alert
        wrapMode: Text.Wrap
        font.family: Theme.mono
        font.pixelSize: Theme.fontSize - 2
    }

    Rectangle { Layout.column: 0; Layout.row: root.slot("footer"); visible: root.shown("footer"); Layout.fillWidth: true; Layout.preferredHeight: 1; color: Theme.line }

    // ---- подвал ----------------------------------------------------
    RowLayout {
        Layout.column: 0
        Layout.row: root.slot("footer", 1)
        visible: root.shown("footer")
        Layout.fillWidth: true
        spacing: 8

        Text {
            text: WidgetPrefs.label("клик: подключить / отключить", "Click to connect or disconnect")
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
