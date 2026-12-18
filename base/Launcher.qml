import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Wayland

// Полноэкранный оверлей-лаунчер. Открывается по IPC:
//   qs -c kiroshi ipc call kiroshi toggleLauncher
PanelWindow {
    id: root

    readonly property var requestedScreen: Ui.launcherOpen && launcherOutput.ready ? launcherOutput.target : null
    property var lastOutput: null
    property real launcherOpacity: 0
    onRequestedScreenChanged: {
        if (requestedScreen) {
            closeFade.stop()
            lastOutput = requestedScreen
            launcherOpacity = 1
        } else if (launcherOpacity > 0) {
            closeFade.start()
        }
    }
    NumberAnimation {
        id: closeFade
        target: root
        property: "launcherOpacity"
        to: 0
        duration: 110
        easing.type: Easing.OutQuad
    }

    visible: launcherOpacity > 0 && (Ui.launcherOpen ? requestedScreen !== null && screen === requestedScreen : lastOutput !== null)
    mask: Ui.launcherOpen ? null : emptyInput
    Region { id: emptyInput }
    focusable: true
    color: "transparent"
    exclusiveZone: 0
    anchors.top: true
    anchors.bottom: true
    anchors.left: true
    anchors.right: true

    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "kiroshi-launcher"
    WlrLayershell.keyboardFocus: root.visible && Ui.launcherOpen ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

    ActiveOutput { id: launcherOutput; requested: Ui.launcherOpen }
    screen: requestedScreen || lastOutput

    // ---------------------------------------------------------------
    property var apps: {
        const list = DesktopEntries.applications.values.filter(a => !a.noDisplay)
        return list.slice().sort((a, b) => (a.name || "").localeCompare(b.name || ""))
    }

    readonly property string query: input.text
    property int selected: 0
    readonly property bool clipMode: /^\s*(?:clip|клип)(?:\s|$)/i.test(query)
    property var clipHistory: []
    Process {
        id: clipWatcher
        command: ["wl-paste", "--type", "text", "--watch", Quickshell.shellPath("kiroshi-clip-entry")]
        running: true
        stdout: SplitParser {
            onRead: line => {
                try {
                    const value = decodeURIComponent(line)
                    if (value.length)
                        root.clipHistory = [value, ...root.clipHistory.filter(v => v !== value)].slice(0, 30)
                } catch (e) { /* discard incomplete frames */ }
            }
        }
    }

    // режим терминала: строка, начинающаяся с ">", выполняется как шелл-команда
    readonly property bool isCommand: root.query.trim().startsWith(">")
    readonly property string commandText: root.isCommand ? root.query.trim().substring(1).trim() : ""

    Runner { id: runner }

    // Один процесс обслуживает ввод, пока открыт калькулятор.
    readonly property bool mathQuery: visible && query.length <= 256
        && /^(?:[0-9.,+*/^() \-]|sqrt|abs)+$/.test(query)
        && /[+*/^\-]|(?:sqrt|abs) *\(/.test(query)
    property string answerFor: ""
    property string answer: ""
    Process {
        id: calculator
        property bool ready: false
        command: [Quickshell.shellPath("kiroshi-calc")]
        running: root.mathQuery
        stdinEnabled: true
        onStarted: {
            ready = true
            sendQuery()
        }
        onExited: ready = false
        function sendQuery() {
            if (ready && root.mathQuery)
                write(root.query + "\n")
        }
        stdout: SplitParser {
            onRead: line => {
                const fields = line.split("\t")
                if (fields.length === 2 && fields[0] === root.query) {
                    root.answer = fields[1]
                    root.answerFor = fields[0]
                }
            }
        }
    }
    onQueryChanged: calculator.sendQuery()

    readonly property var matches: {
        if (root.clipMode) {
            const term = root.query.trim().slice(4).trim().toLowerCase()
            return root.clipHistory.filter(v => v.toLowerCase().includes(term)).map(value => ({
                name: value.replace(/\s+/g, " ").slice(0, 180), clipValue: value,
                icon: "edit-paste", comment: ""
            }))
        }
        if (root.isCommand) {
            return [{
                name: root.commandText === "" ? WidgetPrefs.label("(введите команду)", "(enter a command)") : root.commandText,
                comment: WidgetPrefs.label("команда  ⏎", "shell  \u23ce"),
                icon: "utilities-terminal",
                isCommand: true
            }]
        }
        const q = root.query.trim().toLowerCase()
        if (q === "")
            return root.apps
        const apps = rankedApps(root.apps, q)
        if (root.mathQuery && root.answerFor === root.query)
            return [{ name: root.answer, comment: WidgetPrefs.label("Калькулятор", "Calculator"), icon: "accessories-calculator",
                      isCalculator: true }].concat(apps)
        return apps
    }

    function rankedApps(entries, query) {
        const exact = [], prefix = [], partial = [], details = []
        for (const app of entries) {
            const name = (app.name || "").toLowerCase()
            if (name === query || (query === "стим" && name === "steam"))
                exact.push(app)
            else if (name.startsWith(query))
                prefix.push(app)
            else if (name.includes(query))
                partial.push(app)
            else if ((app.genericName || "").toLowerCase().includes(query)
                     || (app.comment || "").toLowerCase().includes(query))
                details.push(app)
        }
        return exact.concat(prefix, partial, details)
    }

    Connections {
        target: Ui
        function onLauncherOpenChanged() {
            if (!Ui.launcherOpen) {
                input.clear()
                root.selected = 0
            }
        }
    }

    onMatchesChanged: selected = 0
    onSelectedChanged: list.positionViewAtIndex(selected, ListView.Contain)

    function open() {
        input.clear()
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
        if (root.clipMode) {
            Quickshell.clipboardText = entry.clipValue
            root.close()
            return
        }
        if (entry.isCalculator === true) {
            input.text = entry.name
            input.cursorPosition = input.text.length
            input.forceActiveFocus()
            return
        }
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
        opacity: root.launcherOpacity
        color: Qt.rgba(0.02, 0.05, 0.10, 0.55)

        MouseArea {
            anchors.fill: parent
            onClicked: root.close()
        }
    }

    // ---- карточка ---------------------------------------------------
    Rectangle {
        id: card
        opacity: root.launcherOpacity
        width: Math.min(Theme.launcherWidth, root.width - 80)
        height: body.implicitHeight
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: parent.top
        anchors.topMargin: Math.round(root.height * 0.14)

        color: Theme.surfaceA
        border.width: Theme.edgeWidth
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
                    text: root.clipMode ? WidgetPrefs.label("БУФЕР ОБМЕНА", "CLIPBOARD") : WidgetPrefs.label("ПРИЛОЖЕНИЯ", "LAUNCHER")
                    color: Theme.accent
                    font.family: Theme.mono
                    font.pixelSize: Theme.fontSize - 1
                    font.letterSpacing: 3
                }

                Item { Layout.fillWidth: true }

                Text {
                    text: root.matches.length + " / " + (root.clipMode ? root.clipHistory.length : root.apps.length)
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
                        onAccepted: root.launch()

                        Keys.onPressed: event => {
                            if (root.clipMode && event.key === Qt.Key_Delete) {
                                const value = root.matches[root.selected]?.clipValue
                                root.clipHistory = root.clipHistory.filter(v => v !== value)
                                event.accepted = true
                            } else if (event.key === Qt.Key_Escape) {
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
                        text: WidgetPrefs.label("приложение   ·   2+2   ·   клип   ·   > команда", "app   ·   2+2   ·   clip   ·   > command")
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
                            textFormat: Text.PlainText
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
                text: root.clipMode && !clipWatcher.running ? WidgetPrefs.label("История недоступна · проверь wl-paste", "History unavailable · check wl-paste")
                    : root.clipMode && !root.clipHistory.length ? WidgetPrefs.label("Скопируй текст, чтобы он появился здесь", "Copy text to see it here")
                    : WidgetPrefs.label("— нет совпадений —", "— No matches —")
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
                    model: root.clipMode ? [["↑ ↓", WidgetPrefs.label("выбор", "select")], ["⏎", WidgetPrefs.label("скопировать", "copy")], ["del", WidgetPrefs.label("удалить", "delete")], ["esc", WidgetPrefs.label("закрыть", "close")]] : [
                        ["↑ ↓", WidgetPrefs.label("выбор", "select")],
                        ["⏎", root.matches[root.selected]?.isCalculator ? WidgetPrefs.label("подставить", "complete") : WidgetPrefs.label("запуск", "launch")],
                        ["esc", WidgetPrefs.label("закрыть", "close")]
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
