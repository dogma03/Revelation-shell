import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import Quickshell.Wayland

// Полноэкранный оверлей-лаунчер. Открывается по IPC:
//   qs -c kiroshi ipc call kiroshi toggleLauncher
PanelWindow {
    id: root

    visible: Ui.launcherOpen
    focusable: true
    color: "transparent"
    exclusiveZone: 0
    anchors.top: true
    anchors.bottom: true
    anchors.left: true
    anchors.right: true

    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "kiroshi-launcher"
    WlrLayershell.keyboardFocus: root.visible ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

    // открываемся на том мониторе, который сейчас в фокусе
    screen: {
        const list = Quickshell.screens
        for (let i = 0; i < list.length; i++) {
            const m = Hyprland.monitorFor(list[i])
            if (m && m.focused)
                return list[i]
        }
        return list.length > 0 ? list[0] : null
    }

    // ---------------------------------------------------------------
    property var apps: {
        const list = DesktopEntries.applications.values.filter(a => !a.noDisplay)
        return list.slice().sort((a, b) => (a.name || "").localeCompare(b.name || ""))
    }

    property string query: ""
    property int selected: 0

    // режим терминала: строка, начинающаяся с ">", выполняется как шелл-команда
    readonly property bool isCommand: root.query.trim().startsWith(">")
    readonly property string commandText: root.isCommand ? root.query.trim().substring(1).trim() : ""

    Runner { id: runner }

    readonly property var matches: {
        if (root.isCommand) {
            return [{
                name: root.commandText === "" ? "(введите команду)" : root.commandText,
                comment: "shell  ⏎",
                icon: "utilities-terminal",
                isCommand: true
            }]
        }
        const q = root.query.trim().toLowerCase()
        if (q === "")
            return root.apps
        return root.apps.filter(a =>
            (a.name || "").toLowerCase().includes(q)
            || (a.genericName || "").toLowerCase().includes(q)
            || (a.comment || "").toLowerCase().includes(q))
    }

    onMatchesChanged: selected = 0
    onSelectedChanged: list.positionViewAtIndex(selected, ListView.Contain)

    function open() {
        root.query = ""
        root.selected = 0
        Ui.launcherOpen = true
        input.forceActiveFocus()
    }

    function close() {
        Ui.launcherOpen = false
    }

    function launch() {
        if (root.isCommand) {
            const command = root.commandText
            root.close()
            if (command !== "")
                runner.run(["bash", "-lc", command])
            return
        }
        const entry = root.matches[root.selected]
        if (!entry)
            return
        root.close()
        entry.execute()
    }

    function move(delta) {
        if (root.matches.length === 0)
            return
        root.selected = Math.max(0, Math.min(root.matches.length - 1, root.selected + delta))
    }

    // ---- затемнение фона ------------------------------------------
    Rectangle {
        anchors.fill: parent
        color: Qt.rgba(0.02, 0.05, 0.10, 0.55)

        MouseArea {
            anchors.fill: parent
            onClicked: root.close()
        }
    }

    // ---- карточка ---------------------------------------------------
    Rectangle {
        id: card
        width: Math.min(Theme.launcherWidth, root.width - 80)
        height: body.implicitHeight
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: parent.top
        anchors.topMargin: Math.round(root.height * 0.14)

        color: Theme.surfaceA
        border.width: 1
        border.color: Theme.line
        radius: Theme.radius

        // перехватываем клики, чтобы они не закрывали лаунчер
        MouseArea { anchors.fill: parent }

        ColumnLayout {
            id: body
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            spacing: 0

            // акцентная кромка
            Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: 2
                color: Theme.accent
            }

            // шапка
            RowLayout {
                Layout.fillWidth: true
                Layout.leftMargin: 14
                Layout.rightMargin: 14
                Layout.topMargin: 8
                Layout.bottomMargin: 4
                spacing: 8

                Text {
                    text: "LAUNCHER"
                    color: Theme.accent
                    font.family: Theme.mono
                    font.pixelSize: Theme.fontSize - 1
                    font.letterSpacing: 3
                }

                Item { Layout.fillWidth: true }

                Text {
                    text: root.matches.length + " / " + root.apps.length
                    color: Theme.dim
                    font.family: Theme.mono
                    font.pixelSize: Theme.fontSize - 1
                }
            }

            // поле поиска
            RowLayout {
                Layout.fillWidth: true
                Layout.leftMargin: 14
                Layout.rightMargin: 14
                Layout.topMargin: 2
                Layout.bottomMargin: 8
                spacing: 8

                Text {
                    Layout.alignment: Qt.AlignVCenter
                    text: "❯"
                    color: Theme.accent
                    font.family: Theme.mono
                    font.pixelSize: Theme.fontSize + 2
                }

                Item {
                    Layout.fillWidth: true
                    Layout.preferredHeight: Theme.fontSize + 12

                    TextInput {
                        id: input
                        anchors.fill: parent
                        anchors.leftMargin: 0
                        verticalAlignment: TextInput.AlignVCenter
                        color: Theme.fg
                        font.family: Theme.mono
                        font.pixelSize: Theme.fontSize + 2
                        selectionColor: Theme.accent
                        selectedTextColor: Theme.bg
                        clip: true
                        focus: true
                        onTextChanged: root.query = text
                        onAccepted: root.launch()

                        Keys.onPressed: event => {
                            if (event.key === Qt.Key_Escape) {
                                root.close()
                                event.accepted = true
                            } else if (event.key === Qt.Key_Down) {
                                root.move(1)
                                event.accepted = true
                            } else if (event.key === Qt.Key_Up) {
                                root.move(-1)
                                event.accepted = true
                            } else if (event.key === Qt.Key_PageDown) {
                                root.move(Theme.launcherRows)
                                event.accepted = true
                            } else if (event.key === Qt.Key_PageUp) {
                                root.move(-Theme.launcherRows)
                                event.accepted = true
                            }
                        }
                    }

                    Text {
                        anchors.fill: parent
                        verticalAlignment: Text.AlignVCenter
                        visible: input.text === ""
                        text: "поиск приложения…   ·   > команда"
                        color: Theme.dim
                        font.family: Theme.mono
                        font.pixelSize: Theme.fontSize + 2
                    }
                }
            }

            Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: 1
                color: Theme.line
            }

            // список
            ListView {
                id: list
                Layout.fillWidth: true
                Layout.preferredHeight: Math.min(Theme.launcherRows, Math.max(1, root.matches.length))
                                        * Theme.launcherRowHeight
                clip: true
                model: root.matches
                currentIndex: root.selected
                boundsBehavior: Flickable.StopAtBounds

                delegate: Rectangle {
                    id: row
                    required property var modelData
                    required property int index

                    width: list.width
                    height: Theme.launcherRowHeight
                    color: index === root.selected ? Qt.rgba(0.31, 0.64, 0.68, 0.14) : "transparent"

                    Rectangle {
                        visible: row.index === root.selected
                        width: 2
                        height: parent.height
                        color: Theme.accent
                    }

                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 14
                        anchors.rightMargin: 14
                        spacing: 10

                        Text {
                            Layout.preferredWidth: 22
                            text: (row.index + 1 < 10 ? "0" : "") + (row.index + 1)
                            color: row.index === root.selected ? Theme.accent : Theme.dim
                            font.family: Theme.mono
                            font.pixelSize: Theme.fontSize - 1
                        }

                        Image {
                            visible: source !== ""
                            Layout.preferredWidth: 16
                            Layout.preferredHeight: 16
                            fillMode: Image.PreserveAspectFit
                            source: Quickshell.iconPath(row.modelData.icon, true)
                        }

                        Text {
                            Layout.fillWidth: true
                            text: row.modelData.name
                            color: row.index === root.selected ? Theme.fg : Theme.muted
                            elide: Text.ElideRight
                            font.family: Theme.mono
                            font.pixelSize: Theme.fontSize
                        }

                        Text {
                            Layout.maximumWidth: 240
                            text: row.modelData.comment || ""
                            color: Theme.dim
                            elide: Text.ElideRight
                            visible: text !== ""
                            font.family: Theme.mono
                            font.pixelSize: Theme.fontSize - 1
                        }
                    }

                    MouseArea {
                        anchors.fill: parent
                        hoverEnabled: true
                        onEntered: root.selected = row.index
                        onClicked: {
                            root.selected = row.index
                            root.launch()
                        }
                    }
                }
            }

            // ничего не нашлось
            Text {
                Layout.fillWidth: true
                Layout.preferredHeight: Theme.launcherRowHeight
                horizontalAlignment: Text.AlignHCenter
                verticalAlignment: Text.AlignVCenter
                visible: root.matches.length === 0
                text: "— нет совпадений —"
                color: Theme.dim
                font.family: Theme.mono
                font.pixelSize: Theme.fontSize
            }

            Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: 1
                color: Theme.line
            }

            // подсказки
            RowLayout {
                Layout.fillWidth: true
                Layout.leftMargin: 14
                Layout.rightMargin: 14
                Layout.topMargin: 6
                Layout.bottomMargin: 8
                spacing: 14

                Repeater {
                    model: [
                        ["↑ ↓", "выбор"],
                        ["⏎", "запуск"],
                        ["esc", "закрыть"]
                    ]

                    delegate: RowLayout {
                        required property var modelData
                        spacing: 5
                        Text {
                            text: modelData[0]
                            color: Theme.muted
                            font.family: Theme.mono
                            font.pixelSize: Theme.fontSize - 1
                        }
                        Text {
                            text: modelData[1]
                            color: Theme.dim
                            font.family: Theme.mono
                            font.pixelSize: Theme.fontSize - 1
                        }
                    }
                }

                Item { Layout.fillWidth: true }
            }
        }
    }

    IpcHandler {
        target: "kiroshi"

        function toggleLauncher(): void { Ui.toggleLauncher() }

        function openLauncher(): void { root.open() }
        function closeLauncher(): void { root.close() }

        function toggleSys(): void { Ui.toggleSys() }
        function toggleCalendar(): void { Ui.toggleCalendar() }
        function togglePower(): void { Ui.togglePower() }
        function toggleWallpaper(): void { Ui.toggleWallpaper() }
        function randomWallpaper(): void { Wallpaper.random() }

        function toggleNotifications(): void { Ui.toggleNotify() }
        function clearNotifications(): void { Notif.clearHistory() }
        function toggleDnd(): void { Notif.dnd = !Notif.dnd }
        function toggleWifi(): void { Ui.toggleWifi() }
        function rescanWifi(): void { Net.rescan() }
        function toggleBluetooth(): void { Ui.toggleBt() }
        function toggleLayout(): void { KbLayout.next() }
    }
}
