import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import "SettingsIndex.js" as Settings
import "TimerUtils.js" as Time

// Полноэкранный оверлей-лаунчер. Открывается по IPC:
//   qs -c kiroshi ipc call kiroshi toggleLauncher
PanelWindow {
    id: root
    readonly property bool terminal: WidgetPrefs.asciiLauncher
    readonly property color ink: terminal ? WidgetPrefs.asciiColor || Theme.accent : Theme.accent
    readonly property color hint: terminal ? Theme.muted : Theme.dim
    readonly property string typeface: terminal ? WidgetPrefs.asciiFont : Theme.mono
    Component {
        id: blockCursor
        Rectangle { width: 8; color: root.ink; opacity: 0.72 }
    }

    readonly property var requestedScreen: Ui.launcherOpen && launcherOutput.ready ? launcherOutput.target : null
    visible: card.present
    mask: Ui.launcherOpen ? null : emptyInput
    Region { id: emptyInput }
    focusable: Ui.launcherOpen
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
    screen: card.shownScreen

    // ---------------------------------------------------------------
    // The IPC handlers, clipboard watcher and command runner stay available
    // while closed. Release the model and list delegates after the last frame.
    readonly property bool browsing: Ui.launcherOpen || card.present
    // Connect to desktop entries while browsing. A rescan can emit one
    // notification per file, so sort one snapshot per burst.
    readonly property var applicationModel: browsing ? DesktopEntries.applications : null
    property var entries: []
    function syncEntries() {
        entries = applicationModel ? Array.from(applicationModel.values) : []
    }
    onApplicationModelChanged: syncEntries()
    Connections {
        target: root.applicationModel
        function onValuesChanged() { if (root.browsing) Qt.callLater(root.syncEntries) }
    }
    readonly property var apps: {
        const list = entries.filter(a => a && !a.noDisplay)
        return list.sort((a, b) => (a.name || "").localeCompare(b.name || ""))
    }
    readonly property bool filteringApps: browsing && !!query.trim() && !isCommand && !clipMode
        && !timerMode && !settingsMode
    readonly property var appIndex: filteringApps ? apps.filter(app => !!app).map(app => ({
        app, name: (app.name || "").toLowerCase(), generic: (app.genericName || "").toLowerCase(),
        comment: (app.comment || "").toLowerCase()
    })) : []

    readonly property string query: input.text
    property int selected: 0
    readonly property bool clipMode: !WidgetPrefs.presenting && /^\s*(?:clip|клип)(?:\s|$)/i.test(query)
    readonly property bool timerMode: /^\s*(?:таймер|timer)(?:\s|$)/i.test(query)
    readonly property bool settingsMode: /^\s*(?:настройки|settings|set)(?:\s|$)/i.test(query)
    readonly property var selection: matches[selected]
    readonly property bool showingSettings: settingsMode || !!selection?.actionKey
    readonly property string enterLabel: selection?.cancelTimer ? WidgetPrefs.label("отменить","cancel")
        : selection?.timer ? WidgetPrefs.label("запустить","start")
        : selection?.isCalculator ? WidgetPrefs.label("подставить","complete")
        : showingSettings ? WidgetPrefs.label("открыть","open") : WidgetPrefs.label("запуск","launch")
    Connections {
        target: QuickTimers
        function onShowRequested() {
            Ui.closeAll()
            root.open()
            input.text = WidgetPrefs.label("таймер ","timer ")
            input.cursorPosition = input.text.length
        }
    }
    property var clipHistory: []
    Process {
        id: clipWatcher
        command: ["wl-paste", "--type", "text", "--watch", Quickshell.shellPath("kiroshi-clip-entry")]
        running: !WidgetPrefs.presenting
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
        if (!browsing) return []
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
        if (root.timerMode) return QuickTimers.suggestions(root.query)
        const settings = Settings.search(q, WidgetPrefs.language === "en")
        if (root.settingsMode) return settings
        const apps = rankedApps(root.appIndex, q)
        if (root.mathQuery && root.answerFor === root.query)
            return [{ name: root.answer, comment: WidgetPrefs.label("Калькулятор", "Calculator"), icon: "accessories-calculator",
                      isCalculator: true }].concat(apps)
        const top = !settings.length || apps[0]?.name?.toLowerCase() === q ? apps.length
            : settings[0].score >= 2 ? 0 : Math.min(3,apps.length)
        return apps.slice(0,top).concat(settings,apps.slice(top))
    }

    function rankedApps(entries, query) {
        const exact = [], prefix = [], partial = [], details = []
        for (const entry of entries) {
            const app = entry.app, name = entry.name
            if (name === query || (query === "стим" && name === "steam"))
                exact.push(app)
            else if (name.startsWith(query))
                prefix.push(app)
            else if (name.includes(query))
                partial.push(app)
            else if (entry.generic.includes(query) || entry.comment.includes(query))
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
        const entry = root.selection
        if (!entry)
            return
        if (root.clipMode) {
            Quickshell.clipboardText = entry.clipValue
            root.close()
            return
        }
        if (entry.hint) return
        if (entry.timer) {
            QuickTimers.add(entry.timer)
            root.close()
            return
        }
        if (entry.cancelTimer) {
            QuickTimers.remove(entry.cancelTimer)
            if (!QuickTimers.entries.length) root.close()
            return
        }
        if (entry.actionKey) {
            const app = DesktopEntries.byId("kiroshi-control")
            const command = app?.command?.length ? Array.from(app.command) : ["kiroshi-control"]
            Quickshell.execDetached(command.concat(["--section",entry.actionKey]))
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
        opacity: card.progress
        color: Qt.rgba(0.02, 0.05, 0.10, WidgetPrefs.panelShade || 0.55)

        MouseArea {
            anchors.fill: parent
            onClicked: root.close()
        }
    }

    // ---- карточка ---------------------------------------------------
    PanelEntrance {
        id: card
        requested: !!root.requestedScreen
        requestedScreen: root.requestedScreen
        fromBottom: false
        pivot: 0.5
        effectInk: root.ink
        allowAscii: root.terminal
        width: Math.min(Theme.launcherWidth, root.width - 80)
        height: body.implicitHeight
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: parent.top
        anchors.topMargin: Math.round(root.height * 0.14)

        color: root.terminal ? Theme.bg : Theme.surfaceA
        border.width: root.terminal ? 0 : Theme.edgeWidth
        border.color: Theme.line
        radius: Theme.radius

        // перехватываем клики, чтобы они не закрывали лаунчер
        MouseArea { anchors.fill: parent }
        AsciiFrame { visible: root.terminal; heavy: true; ink: root.ink }

        ColumnLayout {
            id: body
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            spacing: 0

            // акцентная кромка
            Rectangle {
                Layout.fillWidth: true
                visible: !root.terminal
                Layout.preferredHeight: 2
                color: Theme.accent
            }

            // шапка
            RowLayout {
                Layout.fillWidth: true
                Layout.leftMargin: 14
                Layout.rightMargin: 14
                Layout.topMargin: root.terminal ? 16 : 8
                Layout.bottomMargin: 4
                spacing: 8

                Text {
                    text: (root.terminal ? "▰▰ REVELATION / " : "")
                        + (root.timerMode ? WidgetPrefs.label("ТАЙМЕРЫ", "TIMERS") : root.showingSettings ? WidgetPrefs.label("НАСТРОЙКИ","SETTINGS")
                           : root.clipMode ? WidgetPrefs.label("БУФЕР ОБМЕНА", "CLIPBOARD") : WidgetPrefs.label("ПРИЛОЖЕНИЯ", "LAUNCHER"))
                    Layout.fillWidth: root.terminal
                    elide: Text.ElideRight
                    color: root.ink
                    font.family: root.typeface
                    font.pixelSize: Theme.fontSize - 1
                    font.letterSpacing: 3
                }

                Item { Layout.fillWidth: true; visible: !root.terminal }

                Text {
                    text: root.timerMode || root.showingSettings || root.matches.length > root.apps.length && !root.clipMode
                        ? String(root.matches.length) : root.matches.length + " / " + (root.clipMode ? root.clipHistory.length : root.apps.length)
                    color: root.hint
                    font.family: root.typeface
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
                    text: root.terminal ? (root.clipMode ? "clip>" : "~ $") : "❯"
                    color: root.ink
                    font.family: root.typeface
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
                        cursorDelegate: root.terminal ? blockCursor : null
                        font.family: root.typeface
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
                        anchors.leftMargin: root.terminal ? 12 : 0
                        elide: Text.ElideRight
                        visible: input.text === ""
                        text: WidgetPrefs.label("приложение  ·  рамки  ·  таймер 15м  ·  клип  ·  2+2  ·  >","app  ·  borders  ·  timer 15m  ·  clip  ·  2+2  ·  >")
                        color: root.hint
                        font.family: root.typeface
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
                    color: index === root.selected ? (root.terminal ? Qt.rgba(root.ink.r,root.ink.g,root.ink.b,0.18)
                            : Qt.rgba(0.31, 0.64, 0.68, 0.14)) : "transparent"

                    Rectangle {
                        visible: !root.terminal && row.index === root.selected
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
                            Layout.preferredWidth: root.terminal ? 52 : 22
                            readonly property string number: String(row.index + 1).padStart(2,"0")
                            text: root.terminal ? (row.index === root.selected ? "▶ " : "  ") + "[" + number + "]" : number
                            color: row.index === root.selected ? root.ink : root.hint
                            font.family: root.typeface
                            font.pixelSize: Theme.fontSize - 1
                        }

                        Image {
                            visible: !root.terminal && source !== ""
                            Layout.preferredWidth: 16
                            Layout.preferredHeight: 16
                            fillMode: Image.PreserveAspectFit
                            asynchronous: true
                            sourceSize: Qt.size(16,16)
                            source: root.terminal || !row.modelData?.icon ? "" : Quickshell.iconPath(row.modelData.icon, true)
                        }

                        Text {
                            Layout.fillWidth: true
                            textFormat: Text.PlainText
                            text: row.modelData?.name || ""
                            color: row.index === root.selected ? Theme.fg : Theme.muted
                            elide: Text.ElideRight
                            font.family: root.typeface
                            font.pixelSize: Theme.fontSize
                        }

                        Text {
                            Layout.maximumWidth: 240
                            textFormat: Text.PlainText
                            text: row.modelData?.cancelTimer
                                ? Time.duration(row.modelData.cancelTimer.due-QuickTimers.now)+"  ·  "+row.modelData.comment
                                : row.modelData?.comment || ""
                            color: root.hint
                            elide: Text.ElideRight
                            visible: text !== ""
                            font.family: root.typeface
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
                color: root.hint
                font.family: root.typeface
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
                Layout.bottomMargin: root.terminal ? 16 : 8
                spacing: 14

                Repeater {
                    model: root.clipMode ? [["↑ ↓", WidgetPrefs.label("выбор", "select")], ["⏎", WidgetPrefs.label("скопировать", "copy")], ["del", WidgetPrefs.label("удалить", "delete")], ["esc", WidgetPrefs.label("закрыть", "close")]] : [
                        ["↑ ↓", WidgetPrefs.label("выбор", "select")],
                        ["⏎", root.enterLabel],
                        ["esc", WidgetPrefs.label("закрыть", "close")]
                    ]

                    delegate: RowLayout {
                        required property var modelData
                        visible: modelData[0] !== "⏎" || !!root.selection && !root.selection.hint
                        spacing: 5
                        Text {
                            text: root.terminal ? "[" + modelData[0] + "]" : modelData[0]
                            color: Theme.muted
                            font.family: root.typeface
                            font.pixelSize: Theme.fontSize - 1
                        }
                        Text {
                            text: modelData[1]
                            color: root.hint
                            font.family: root.typeface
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
