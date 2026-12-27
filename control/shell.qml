pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Dialogs as Dialogs
import QtQuick.Layouts
import QtQuick.Controls.Basic as C
import Quickshell
import Quickshell.Io
import Quickshell.Wayland as Wayland
import Quickshell.Services.Mpris
import "." as Revelation
import "SettingsIndex.js" as Settings

ShellRoot {
    id: root
    property bool outputRequested: true

    IpcHandler {
        target: "kiroshi-control"
        function openSection(key: string): void {
            show()
            win.goTo(key)
        }
        function show() {
            root.outputRequested = false
            Qt.callLater(() => root.outputRequested = true)
            win.visible = true
            win.minimized = false
            win.contentItem.Window.window?.requestActivate()
        }
    }

    Revelation.ActiveOutput {
        id: controlOutput
        requested: root.outputRequested
    }

    FloatingWindow {
        id: win
        onClosed: Qt.quit()
        title: "Life Vision Revelation Control"
        implicitWidth: 840
        implicitHeight: 720
        screen: controlOutput.target
        Revelation.ControlPalette { id: theme }
        color: theme.background
        readonly property color accent: theme.accent
        readonly property var lightColors: WidgetPrefs.lightColors(theme.rawAccent,theme.wal.scheme)
        readonly property color ink: theme.ink
        readonly property color muted: theme.muted
        readonly property color surface: theme.surface
        readonly property color line: theme.line
        readonly property color hoverColor: theme.hover
        readonly property string mono: WidgetPrefs.interfaceFont
        property int page: 0
        property string systemTopic: "shortcuts"
        property bool treeView: false
        property bool panelEditor: false
        property bool pagesReady: false
        // Build the requested page only. Keep a page alive when it owns
        // an unsaved draft, a job or an archive that is awaiting review.
        component PageSlot: Loader {
            required property int number
            Layout.fillWidth: true
            readonly property bool selected: win.pagesReady && win.page === number && (number !== 5 || !win.panelEditor)
            visible: selected
            active: false
            // Sample retain before unloading. A binding on item would also
            // re-evaluate itself when unloading sets item to null.
            onSelectedChanged: active = selected || item?.retain === true
        }
        component SettingsPage: ColumnLayout {
            property bool retain: false
            spacing: 12
        }
        function goTo(key) {
            const topic = Settings.find(key)
            if (!topic) return
            if (topic[1] === 5) panelEditor = key === "panels"
            if (topic[1] === 9) systemTopic = key
            if (key === "tree" || key === "disk") treeView = key === "tree"
            page = topic[1]
            navigate.destination = ({ping:"pingEnabled",energy:"batteryHistory"})[key] || "jump-"+key
            navigate.restart()
        }
        Timer {
            id: navigate
            property string destination: ""
            // Wait for the destination page's loader and layout pass.
            interval: 70
            function findItem(parent) {
                if (parent.objectName === destination) return parent
                for (const item of parent.children) {
                    if (!item.visible) continue
                    const found = findItem(item)
                    if (found) return found
                }
                return null
            }
            onTriggered: {
                const item = findItem(contentColumn)
                const view = scroll.contentItem
                const y = item ? item.mapToItem(contentColumn,0,0).y - 12 : 0
                view.contentY = Math.max(0,Math.min(y,view.contentHeight-view.height))
            }
        }
        Revelation.SettingsGuard { id: guard }
        Component.onCompleted: {
            WidgetPrefs.changeGuard = guard
            goTo(Quickshell.env("KIROSHI_SECTION") || "")
            pagesReady = true
        }
        property string status: ""
        property string details: ""

        property var firmware: ({active:"", targets:{}})
        property string powerError: ""
        readonly property string firmwareTarget: firmware.targets?.[WidgetPrefs.powerMode] || ""
        readonly property bool powerBusy: probe.running || switchPower.running || powerWriter.running || chargeWriter.running
        readonly property bool needsTuning: WidgetPrefs.maximumSaving && (firmware.boostEnabled === true
            || (!!firmwareTarget && firmwareTarget !== firmware.active) || firmware.eppSaving < firmware.eppTotal)
        readonly property bool needsRestore: !WidgetPrefs.maximumSaving && (!!firmware.maximumManaged
            || (!!firmware.boostManaged && !WidgetPrefs.ultraSaving))
        onPageChanged: {
            navigate.stop()
            toolMessage = ""
            if (page === 3) { probe.running = true; idleQuery.running = true }
            Qt.callLater(() => scroll.contentItem.contentY = 0)
        }
        Process {
            id: probe
            command: [Quickshell.env("KIROSHI_CONTROL_BIN"), "power-status"]
            stdout: SplitParser {
                onRead: line => {
                    try { win.firmware = JSON.parse(line) }
                    catch(e) { win.powerError = WidgetPrefs.label("Не удалось прочитать состояние питания", "Could not read power status") }
                }
            }
        }
        Process {
            id: switchPower
            environment: ({KIROSHI_LANGUAGE: WidgetPrefs.language})
            command: [Quickshell.env("KIROSHI_CONTROL_BIN"), "power-set", WidgetPrefs.powerMode]
            stderr: SplitParser { onRead: line => win.powerError = line }
            onExited: code => {
                if (code !== 0 && !win.powerError) win.powerError = WidgetPrefs.label("Системный режим не применён", "System profile was not applied")
                probe.running = true
            }
        }
        function profileName(key) {
            const labels = {"low-power":"Экономия", quiet:"Тихий", cool:"Охлаждение",
                balanced:"Сбалансированный", "balanced-performance":"Баланс и скорость", performance:"Производительность"}
            return WidgetPrefs.label(labels[key] || key, key)
        }
        function selectPower(mode) {
            if (powerBusy || !WidgetPrefs.powerModes.includes(mode)) return
            powerError = ""
            const maximum = mode === "maximum" || WidgetPrefs.maximumSaving || !!firmware.maximumManaged
            const boost = mode === "ultra" ? firmware.boostEnabled === true : !!firmware.boostManaged
            // Display, lighting and shell changes work even without an authorization agent.
            if (maximum || !boost) WidgetPrefs.save("powerMode", mode)
            if (maximum && WidgetPrefs.powerMode !== mode) return
            if (maximum || boost) {
                powerWriter.mode = mode
                powerWriter.saved = maximum
                powerWriter.exec([Quickshell.env("KIROSHI_CONTROL_BIN"), "power-mode", mode])
            }
        }
        Process {
            id: powerWriter
            environment: ({KIROSHI_LANGUAGE: WidgetPrefs.language})
            property string mode: ""
            property bool saved: false
            onExited: code => {
                if (code === 0) {
                    if (!saved) WidgetPrefs.save("powerMode", mode)
                } else if (mode === "maximum") {
                    win.powerError = WidgetPrefs.label("Оболочка перешла в режим экономии. Не все настройки ноутбука применены. Проверь авторизацию polkit.",
                        "Shell power saving is on. Some laptop settings were not applied. Check polkit authorization.")
                } else {
                    win.powerError = WidgetPrefs.label("Не удалось изменить все настройки ноутбука. Проверь авторизацию polkit и повтори попытку.",
                        "Could not change all laptop settings. Check polkit authorization and retry.")
                }
                probe.running = true
            }
        }
        Process {
            id: chargeWriter
            environment: ({KIROSHI_LANGUAGE: WidgetPrefs.language})
            stderr: SplitParser { onRead: line => win.powerError = line }
            onExited: code => {
                if (code !== 0 && !win.powerError) win.powerError = WidgetPrefs.label("Не удалось изменить предел заряда", "Could not change the charge limit")
                probe.running = true
            }
        }
        component Label: Text {
            color: win.ink
            font.family: win.mono
            font.pixelSize: 13
            textFormat: Text.PlainText
            verticalAlignment: Text.AlignVCenter
        }
        component Action: Revelation.PageAction { theme: win }
        component SettingCheck: Revelation.OptionCheck { theme: win }
        component Choice: C.ComboBox {
            id: choice
            implicitWidth: 160
            implicitHeight: 32
            font.family: win.mono
            palette.button: win.surface
            palette.window: win.surface
            palette.base: win.surface
            palette.text: win.ink
            palette.windowText: win.ink
            palette.buttonText: win.ink
            palette.highlight: win.accent
            palette.highlightedText: win.color
            leftPadding: 10; rightPadding: 24
            contentItem: Label { text: choice.displayText; font.pixelSize: 13 }
            indicator: Label { x: choice.width-width-11; anchors.verticalCenter: parent.verticalCenter; text: "⌄"; color: win.accent }
            background: Rectangle { radius: 0; color: win.surface; border.color: choice.activeFocus || choice.hovered ? win.accent : win.line }
        }
        component AsciiField: C.TextField {
            font.family: WidgetPrefs.asciiFont
            font.pixelSize: 13
            color: win.ink
            padding: 8
            selectByMouse: true
            placeholderTextColor: win.muted
            selectionColor: win.accent
            selectedTextColor: win.color
            background: Rectangle { color: win.surface; border.color: parent.activeFocus ? win.accent : win.line }
        }
        component Section: Label { font.pixelSize: 17; font.bold: true; color: win.accent }

        component Hint: Label {
            Layout.fillWidth: true
            wrapMode: Text.Wrap
            color: win.muted
        }
        component ToolAction: Action {
            required property string command
            objectName: "tool-" + command
            enabled: !WidgetPrefs.presenting && !toolCall.running && !minimizeDelay.running && !clearWait.running
            onClicked: win.sendTool(command, true)
        }
        component ClearLog: Action {
            id: clear
            required property string journal
            property bool armed: false
            enabled: !toolCall.running && !minimizeDelay.running && !clearWait.running
            text: armed ? WidgetPrefs.label("Подтвердить", "Confirm") : WidgetPrefs.label("Очистить","Clear")
            onClicked: {
                if (armed) win.sendTool("clear:" + journal, false)
                armed = !armed
            }
            Timer { running: clear.armed; interval: 4000; onTriggered: clear.armed = false }
        }
        property string toolMessage: ""
        property string pauseLabel: ""
        function sendTool(action, minimize) {
            if (toolCall.running || minimizeDelay.running || clearWait.running) return
            clearWait.tries = 0
            toolMessage = ""
            toolCall.action = action
            toolCall.reply = ""
            toolCall.minimize = minimize
            if (minimize) {
                minimized = true
                minimizeDelay.restart()
            } else toolCall.running = true
        }
        Timer {
            id: minimizeDelay
            interval: 250
            onTriggered: toolCall.running = true
        }
        Timer {
            id: clearWait
            interval: 180
            property int tries: 0
            onTriggered: {
                toolCall.action = "cleared:" + toolCall.action.split(":")[1]
                toolCall.reply = ""
                toolCall.running = true
            }
        }
        Process {
            id: toolCall
            property string action
            property string reply
            property bool minimize: false
            command: ["qs","-c","kiroshi","ipc","call","kiroshiTools","run",action]
            stdout: StdioCollector { onStreamFinished: toolCall.reply = text.trim() }
            onExited: code => {
                if (action.startsWith("clear:") || action.startsWith("cleared:")) {
                    if (!code && reply === "pending" && clearWait.tries++ < 8) {
                        win.toolMessage = WidgetPrefs.label("Очистка истории…","Clearing history…")
                        clearWait.restart()
                    } else {
                        win.toolMessage = !code && reply === "ok" ? WidgetPrefs.label("История очищена","History cleared")
                            : WidgetPrefs.label("Не удалось подтвердить очистку истории","Could not confirm history deletion")
                    }
                    return
                }
                if (!code && reply === "ok") {
                    if (action.startsWith("pause:")) idleRefresh.restart()
                    return
                }
                if (minimize) win.minimized = false
                const errors = {
                    "private": WidgetPrefs.label("Заверши демонстрацию экрана", "Turn off presentation mode"),
                    "no-mango": WidgetPrefs.label("Нужен сеанс MangoWM", "Requires MangoWM"),
                    "no-history": WidgetPrefs.label("Сначала включи учёт времени", "Enable activity tracking first"),
                    "no-player": WidgetPrefs.label("Нет активного плеера MPRIS", "No active MPRIS player"),
                    "no-app": WidgetPrefs.label("Приложение уже закрыто", "The application has closed"),
                    "permanent": WidgetPrefs.label("Заставка уже отключена", "The screensaver is already disabled")
                }
                win.toolMessage = errors[reply] || WidgetPrefs.label("Запусти обновлённую оболочку Revelation.", "Start the updated Revelation shell.")
            }
        }
        Timer { id: idleRefresh; interval: 100; onTriggered: idleQuery.running = true }
        Timer {
            running: win.page === 3 && !!win.pauseLabel && win.visible && !win.minimized
            interval: 15000
            repeat: true
            onTriggered: idleQuery.running = true
        }
        Process {
            id: idleQuery
            command: ["qs","-c","kiroshi","ipc","call","kiroshiTools","run","pause:status"]
            stdout: StdioCollector { onStreamFinished: win.pauseLabel = text.trim() === "off" ? "" : text.trim() }
            onExited: code => { if (code !== 0) win.pauseLabel = "" }
        }
        Process {
            id: installer
            environment: ({KIROSHI_LANGUAGE: WidgetPrefs.language})
            command: [Quickshell.env("KIROSHI_CONTROL_BIN"), "install"]
            stdout: SplitParser { onRead: line => win.details = (win.details+"\n"+line).slice(-4000) }
            stderr: SplitParser { onRead: line => win.details = (win.details+"\n"+line).slice(-4000) }
            onExited: code => win.status = code === 0 ? WidgetPrefs.label("Установка завершена", "Installation complete") : WidgetPrefs.label("Не удалось установить Revelation", "Could not install Revelation")
        }
        Process {
            id: launch
            command: ["qs", "-n", "-d", "-c", "kiroshi"]
            onExited: code => win.status = code === 0 ? WidgetPrefs.label("Revelation запущен", "Revelation is running") : WidgetPrefs.label("Ошибка запуска Revelation", "Could not start Revelation")
            stderr: SplitParser { onRead: line => win.details = (win.details+"\n"+line).slice(-4000) }
        }
        property var backupSections: ({})
        property var chosenSections: []
        property string backupUrl: ""
        property string backupMessage: ""
        readonly property var sectionNames: ({ascii:WidgetPrefs.label("Оформление ASCII", "ASCII effects"), widgets:WidgetPrefs.label("Расположение виджетов", "Widget positions"), appearance:WidgetPrefs.label("Оформление и анимации", "Appearance and animations"),
                                              power:WidgetPrefs.label("Режим питания Revelation", "Revelation power mode"), notifications:WidgetPrefs.label("Правила уведомлений", "Notification rules")})
        function runBackup(action, url) {
            backupMessage = ""
            backupJob.action = action
            backupJob.exec(["python3", Quickshell.shellPath("backup.py"), action, url].concat(
                action === "restore" ? chosenSections : []))
        }
        Dialogs.FileDialog {
            id: backupDialog
            nameFilters: [WidgetPrefs.label("Копии Revelation (*.json)", "Revelation backups (*.json)"), WidgetPrefs.label("Все файлы (*)", "All files (*)")]
            defaultSuffix: "json"
            onAccepted: {
                win.backupSections = ({})
                win.backupUrl = selectedFile.toString()
                win.runBackup(fileMode === Dialogs.FileDialog.SaveFile ? "save" : "inspect", win.backupUrl)
            }
        }
        Process {
            id: backupJob
            environment: ({KIROSHI_LANGUAGE: WidgetPrefs.language})
            property string action
            stdout: SplitParser {
                onRead: line => {
                    if (backupJob.action === "inspect") {
                        win.backupSections = JSON.parse(line)
                        win.chosenSections = Object.keys(win.backupSections)
                    }
                }
            }
            stderr: SplitParser { onRead: line => win.backupMessage = line }
            onExited: code => {
                if (code !== 0) {
                    if (!win.backupMessage) win.backupMessage = WidgetPrefs.label("Не удалось выполнить операцию с копией", "Backup operation failed")
                } else if (action !== "inspect") {
                    win.backupMessage = action === "save" ? WidgetPrefs.label("Копия сохранена", "Backup saved") : WidgetPrefs.label("Выбранные разделы восстановлены", "Selected sections restored")
                    win.backupSections = ({})
                }
            }
        }
        Connections {
            target: WidgetPrefs
            function onLanguageChanged() {
                win.status = ""
                win.details = ""
                win.powerError = ""
                win.backupMessage = ""
                const hadReport = !!win.diagnosticReport
                win.diagnosticReport = ""
                if (hadReport && win.page === 4) diagnostics.running = true
            }
        }
        property string diagnosticReport: ""
        Process {
            id: diagnostics
            environment: ({KIROSHI_LANGUAGE: WidgetPrefs.language})
            command: [Quickshell.env("KIROSHI_CONTROL_BIN"), "diagnostics"]
            stdout: StdioCollector {
                onStreamFinished: if (text.trim()) win.diagnosticReport = text.trim()
            }
            stderr: StdioCollector {
                onStreamFinished: if (text.trim()) win.diagnosticReport = text.trim()
            }
        }
        ColumnLayout {
            anchors.fill: parent
            anchors.margins: win.width < 560 ? 14 : 26
            spacing: 14
            Label {
                text: win.title.toUpperCase()
                color: win.accent
                font.family: win.mono
                font.letterSpacing: 2
                font.bold: true
            }
            RowLayout {
                visible: guard.pending || !!guard.message
                Layout.fillWidth: true
                Label {
                    Layout.fillWidth: true
                    wrapMode: Text.Wrap
                    text: (guard.pending ? WidgetPrefs.label("Откат через ", "Reverting in ") + guard.seconds
                        + WidgetPrefs.label(" с  ", " s  ") : "") + guard.message
                    color: win.accent
                }
                Action {
                    objectName: "revertTrial"
                    visible: guard.pending
                    enabled: !guard.busy
                    text: WidgetPrefs.label("Вернуть", "Revert")
                    onClicked: guard.finish("revert")
                }
                Action {
                    objectName: "confirmTrial"
                    visible: guard.pending
                    enabled: !guard.busy && guard.seconds > 0
                    marked: true
                    text: WidgetPrefs.label("Оставить", "Keep")
                    onClicked: guard.finish("keep")
                }
            }
            RowLayout {
                Label { text: WidgetPrefs.label("Язык интерфейса", "Interface language") }
                Choice {
                    Accessible.name: WidgetPrefs.label("Язык интерфейса", "Interface language")
                    model: [WidgetPrefs.label("Русский", "Russian"), WidgetPrefs.label("Английский", "English")]
                    currentIndex: WidgetPrefs.language === "en" ? 1 : 0
                    onActivated: index => WidgetPrefs.save("language", index === 1 ? "en" : "ru")
                }
            }
            Flow {
                Layout.fillWidth: true
                spacing: 4
                Repeater {
                    model: [WidgetPrefs.label("Рабочий стол", "Desktop"),WidgetPrefs.label("Оформление", "Appearance"),WidgetPrefs.label("Оболочка", "Shell"),WidgetPrefs.label("Питание", "Power"),WidgetPrefs.label("Диагностика", "Diagnostics"),WidgetPrefs.label("Бар", "Bar"),"ASCII",WidgetPrefs.label("Инструменты","Tools"),WidgetPrefs.label("Ресурсы","Resources"),WidgetPrefs.label("Система","System")]
                    Action {
                        required property string modelData
                        required property int index
                        text: modelData
                        leftPadding: 5; rightPadding: 5
                        marked: win.page === index
                        onClicked: win.page = index
                    }
                }
            }
            Rectangle { Layout.fillWidth: true; implicitHeight: 1; color: win.line }
            C.ScrollView {
                id: scroll
                palette.window: win.color
                palette.base: win.surface
                palette.button: win.surface
                palette.text: win.ink
                palette.windowText: win.ink
                palette.buttonText: win.ink
                palette.highlight: win.accent
                palette.highlightedText: win.color
                palette.mid: win.line
                palette.toolTipBase: win.surface
                palette.toolTipText: win.ink
                Layout.fillHeight: true
                Layout.fillWidth: true
                contentWidth: availableWidth
                C.ScrollBar.horizontal.policy: C.ScrollBar.AlwaysOff
                ColumnLayout {
                    id: contentColumn
                    width: scroll.availableWidth
                    spacing: 12
                    Section { text: [WidgetPrefs.label("Виджеты", "Widgets"),WidgetPrefs.label("Внешний вид", "Appearance"),WidgetPrefs.label("Управление оболочкой", "Shell controls"),WidgetPrefs.label("Питание и производительность", "Power and performance"),WidgetPrefs.label("Диагностика оболочки", "Shell diagnostics"),WidgetPrefs.label("Настройка бара", "Bar settings"),WidgetPrefs.label("Режим ASCII", "ASCII mode"),WidgetPrefs.label("Инструменты Revelation","Revelation tools"),WidgetPrefs.label("Ресурсы Revelation","Revelation resources"),WidgetPrefs.label("Система","System")][win.page] }
                    Loader {
                        active: win.page === 9
                        visible: active
                        Layout.fillWidth: true
                        sourceComponent: Revelation.SystemPage { theme: win }
                    }
                    Loader {
                        active: win.page === 8
                        Layout.fillWidth: true
                        visible: active
                        sourceComponent: Revelation.ResourcesPage { theme: win }
                    }
                    Loader {
                        active: win.page === 7
                        Layout.fillWidth: true
                        visible: active
                        sourceComponent: ColumnLayout {
                            spacing: 12
                            Section { objectName: "jump-presentation"; text: WidgetPrefs.label("Режим демонстрации","Presentation mode") }
                            SettingCheck {
                                objectName: "presenting"
                                text: WidgetPrefs.label("Скрывать личное во время трансляции экрана", "Hide personal details while sharing the screen")
                                checked: WidgetPrefs.autoPresentation
                                onClicked: WidgetPrefs.save("autoPresentation", checked)
                            }
                            Hint {
                                text: WidgetPrefs.label(
                                    "При показе экрана через PipeWire в Discord или браузере Revelation скрывает уведомления, заголовки, буфер обмена и личные виджеты. После показа они возвращаются. Отдельные вкладки браузера могут быть не видны PipeWire.",
                                    "Revelation hides notifications, titles, clipboard entries and personal widgets when Discord or a browser shares a screen over PipeWire. They return when sharing stops. Browser tab sharing may bypass PipeWire.")
                            }
                            Hint {
                                visible: WidgetPrefs.autoPresentation
                                color: WidgetPrefs.presenting ? win.accent : win.muted
                                text: WidgetPrefs.presenting ? WidgetPrefs.label("Идёт трансляция · личные данные скрыты", "Sharing · personal details hidden")
                                    : WidgetPrefs.shareState === "unavailable" ? WidgetPrefs.label("PipeWire недоступен · трансляции не определяются", "PipeWire unavailable · sharing detection paused")
                                    : WidgetPrefs.shareState === "idle" ? WidgetPrefs.label("Нет активной трансляции", "No active screen share")
                                    : WidgetPrefs.label("Ожидание ответа оболочки", "Waiting for the shell")
                            }
                            Rectangle { Layout.fillWidth: true; implicitHeight: 1; color: win.line }
                            Section { objectName: "jump-screenshot"; text: WidgetPrefs.label("Оптика", "Optics") }
                            Flow {
                                Layout.fillWidth: true
                                spacing: 6
                                ToolAction { command: "edit"; text: WidgetPrefs.label("Редактор снимков", "Edit screenshot") }
                                ToolAction { command: "scan"; text: WidgetPrefs.label("Сканер", "Scanner") }
                                ToolAction { command: "color"; text: WidgetPrefs.label("Пипетка", "Pick color") }
                                ToolAction { command: "lens"; text: WidgetPrefs.label("Линза", "Magnifier") }
                                ToolAction { command: "inspect"; text: WidgetPrefs.label("Данные окна", "Inspect window") }
                                ToolAction { command: "overview"; text: WidgetPrefs.label("Обзор окон", "Window overview") }
                                Action {
                                    text: WidgetPrefs.label("Закрыть", "Dismiss")
                                    onClicked: win.sendTool("close",false)
                                }
                            }
                            Hint {
                                text: WidgetPrefs.label(
                                    "Выдели область для распознавания текста или QR-кода. Цвет копируется кликом. Закреплённый снимок можно двигать и масштабировать колёсиком. Линза увеличивает кадр на момент запуска. Esc закрывает инструмент.",
                                    "Select a region for OCR or QR. Click a pixel to copy its color. Drag a pinned image and use the wheel to zoom. The magnifier uses a snapshot. Esc closes the tool.")
                            }
                            RowLayout {
                                Layout.fillWidth: true
                                Label { text: WidgetPrefs.label("Сочетания MangoWM", "MangoWM shortcuts"); color: win.accent }
                                Item { Layout.fillWidth: true }
                                Action {
                                    visible: keys.mode === "remove" && keys.missing.length > 0
                                    text: WidgetPrefs.label("Добавить ", "Add ") + "Super + Shift + " + keys.missing.join(", ")
                                    enabled: !keys.running
                                    onClicked: keys.exec(["python3","-I",Quickshell.shellPath("brightness-keys.py"),"add","tools"])
                                }
                                Action {
                                    id: keyAction
                                    objectName: "toolShortcuts"
                                    text: keys.mode === "remove" ? WidgetPrefs.label("Убрать сочетания", "Remove shortcuts")
                                        : keys.mode === "bound" ? WidgetPrefs.label("Клавиши заняты", "Already assigned")
                                        : WidgetPrefs.label("Добавить сочетания", "Add shortcuts")
                                    enabled: !keys.running && ["add","remove"].includes(keys.mode)
                                    onClicked: keys.exec(["python3","-I",Quickshell.shellPath("brightness-keys.py"),keys.mode,"tools"])
                                }
                            }
                            Process {
                                id: keys
                                property string mode: ""
                                property var letters: []
                                property var missing: []
                                property bool changed: false
                                command: ["python3","-I",Quickshell.shellPath("brightness-keys.py"),"status","tools"]
                                running: true
                                stdout: StdioCollector {
                                    onStreamFinished: {
                                        try {
                                            const data = JSON.parse(text)
                                            keys.mode = data.mode
                                            keys.changed = keys.changed || !!data.changed
                                            keys.letters = (data.mode === "remove" ? data.assigned : data.available) || []
                                            keys.missing = (data.available || []).filter(k => !(data.assigned || []).includes(k))
                                        } catch (e) { keys.mode = "error" }
                                    }
                                }
                            }
                            Hint {
                                text: {
                                    if (["missing","error"].includes(keys.mode))
                                        return WidgetPrefs.label("Конфигурация MangoWM недоступна","MangoWM configuration unavailable")
                                    const names = {S:WidgetPrefs.label("сканер","scanner"), E:WidgetPrefs.label("редактор снимков","edit screenshot"),
                                                   Z:WidgetPrefs.label("линза при удержании","hold for magnifier"),
                                                   D:WidgetPrefs.label("данные окна","inspect window"), W:WidgetPrefs.label("обзор","overview")}
                                    const labels = keys.letters.map(key => key+" · "+names[key])
                                    return (labels.length ? "Super + Shift +  " + labels.join("    ") + "\n" : "")
                                        + (keys.changed ? WidgetPrefs.label("Перезагрузи конфигурацию MangoWM один раз или войди в сеанс заново.",
                                                                          "Reload MangoWM configuration once or sign in again.")
                                            : WidgetPrefs.label("Занятые сочетания в config.conf пропускаются.", "Existing shortcuts in config.conf are skipped."))
                                }
                            }
                            Rectangle { Layout.fillWidth: true; implicitHeight: 1; color: win.line }
                            Section { objectName: "jump-rules"; text: WidgetPrefs.label("Правила для приложений", "Application rules") }
                            Hint {
                                text: WidgetPrefs.label(
                                    "Выбери открытое приложение или введи его точный app_id. Правило действует при открытии новых окон в MangoWM. Если монитора нет, окно останется на текущем.",
                                    "Choose a running app or enter its exact app_id. Rules apply to new windows in MangoWM. If a screen is disconnected, the current screen is used.")
                            }
                            Process {
                                id: appList
                                property var names: []
                                command: ["mmsg","get","all-clients"]
                                running: !!Quickshell.env("MANGO_INSTANCE_SIGNATURE") && !WidgetPrefs.presenting
                                stdout: StdioCollector {
                                    onStreamFinished: {
                                        try {
                                            const data = JSON.parse(text)
                                            const ids = (data.clients || data).map(c => c.appid || c.app_id).filter(Boolean)
                                            appList.names = ids.filter((v,i) => ids.indexOf(v) === i).sort()
                                        } catch (e) { appList.names = [] }
                                    }
                                }
                            }
                            RowLayout {
                                Layout.fillWidth: true
                                visible: !WidgetPrefs.presenting && !!Quickshell.env("MANGO_INSTANCE_SIGNATURE")
                                Choice {
                                    objectName: "runningApps"
                                    Layout.fillWidth: true
                                    model: [WidgetPrefs.label("Из открытых окон…","From open windows…")].concat(appList.names)
                                    onActivated: i => { if (i > 0) ruleApp.text = appList.names[i-1]; currentIndex = 0 }
                                }
                                Action {
                                    enabled: !appList.running
                                    text: WidgetPrefs.label("Обновить", "Refresh")
                                    onClicked: appList.running = true
                                }
                            }
                            RowLayout {
                                Layout.fillWidth: true
                                AsciiField {
                                    id: ruleApp
                                    objectName: "ruleApp"
                                    Layout.fillWidth: true
                                    placeholderText: "app_id"
                                    maximumLength: 255
                                    readonly property string app: text.trim()
                                    readonly property bool existing: WidgetPrefs.windowRules.some(rule => rule.app === app)
                                }
                                Choice {
                                    id: ruleTag
                                    objectName: "ruleTag"
                                    implicitWidth: 98
                                    model: [1,2,3,4,5,6,7,8,9].map(t => WidgetPrefs.label("Тег ", "Tag ")+t)
                                }
                                Choice {
                                    id: ruleOutput
                                    objectName: "ruleOutput"
                                    readonly property var outputs: [""].concat(Quickshell.screens.map(s => s.name).filter(Boolean))
                                    model: outputs.map(name => name || WidgetPrefs.label("Текущий", "Current"))
                                    Accessible.name: WidgetPrefs.label("Монитор","Screen")
                                }
                                Action {
                                    objectName: "saveRule"
                                    text: ruleApp.existing ? WidgetPrefs.label("Изменить","Update") : WidgetPrefs.label("Добавить","Add")
                                    enabled: !!ruleApp.app && !/[\u0000-\u001f\u007f]/.test(ruleApp.app) && ruleTag.currentIndex >= 0
                                        && ruleOutput.currentIndex >= 0 && (ruleApp.existing || WidgetPrefs.windowRules.length < 96)
                                    onClicked: {
                                        const rules = WidgetPrefs.windowRules.filter(rule => rule.app !== ruleApp.app)
                                        rules.push({app:ruleApp.app,tag:ruleTag.currentIndex+1,output:ruleOutput.outputs[ruleOutput.currentIndex]})
                                        WidgetPrefs.save("windowRules",rules)
                                        ruleApp.clear()
                                    }
                                }
                            }
                            Repeater {
                                model: WidgetPrefs.presenting ? [] : WidgetPrefs.windowRules
                                RowLayout {
                                    id: ruleRow
                                    required property var modelData
                                    Layout.fillWidth: true
                                    Action {
                                        Layout.fillWidth: true
                                        text: ruleRow.modelData.app
                                        onClicked: {
                                            ruleApp.text = ruleRow.modelData.app
                                            ruleTag.currentIndex = ruleRow.modelData.tag-1
                                            ruleOutput.currentIndex = Math.max(0,ruleOutput.outputs.indexOf(ruleRow.modelData.output))
                                        }
                                    }
                                    Label {
                                        text: WidgetPrefs.label("Тег ", "Tag ") + ruleRow.modelData.tag
                                            + (ruleRow.modelData.output ? " · "+ruleRow.modelData.output : "")
                                    }
                                    Action {
                                        text: WidgetPrefs.label("Удалить", "Remove")
                                        onClicked: WidgetPrefs.save("windowRules",WidgetPrefs.windowRules.filter(r => r.app !== ruleRow.modelData.app))
                                    }
                                }
                            }
                            Section { objectName: "jump-workspace"; text: WidgetPrefs.label("Расположение окон","Workspace restore") }
                            Process {
                                id: workspace
                                property var result: ({})
                                property int count: 0
                                property string action: "status"
                                command: ["python3","-I",Quickshell.shellPath("../base/scripts/workspace.py"),action]
                                running: true
                                function invoke(op) { action = op; running = true }
                                stdout: StdioCollector {
                                    onStreamFinished: {
                                        let response = {}
                                        try { response = JSON.parse(text) } catch(e) { response.status="failed" }
                                        workspace.result = response
                                        if (response.status === "cleared") {
                                            workspace.count = 0
                                            WidgetPrefs.save("restoreWorkspace",false)
                                        } else if (response.count !== undefined) workspace.count = response.count
                                    }
                                }
                            }
                            Flow {
                                Layout.fillWidth: true
                                spacing: 8
                                enabled: !workspace.running && !WidgetPrefs.presenting
                                Action {
                                    objectName: "saveWorkspace"
                                    text: workspace.count ? WidgetPrefs.label("Обновить снимок","Replace snapshot") : WidgetPrefs.label("Сохранить окна","Save workspace")
                                    onClicked: workspace.invoke("save")
                                }
                                Action {
                                    enabled: workspace.count > 0
                                    text: WidgetPrefs.label("Восстановить","Restore")
                                    onClicked: workspace.invoke("restore")
                                }
                                Action {
                                    id: eraseWorkspace
                                    enabled: workspace.count > 0
                                    property bool armed: false
                                    text: armed ? WidgetPrefs.label("Подтвердить","Confirm") : WidgetPrefs.label("Забыть","Forget")
                                    onClicked: { if (armed) workspace.invoke("clear"); armed = !armed }
                                    Timer { running: eraseWorkspace.armed; interval: 4000; onTriggered: eraseWorkspace.armed = false }
                                }
                            }
                            SettingCheck {
                                objectName: "restoreWorkspace"
                                text: WidgetPrefs.label("Восстанавливать при входе в MangoWM","Restore when signing in to MangoWM")
                                enabled: !workspace.running && (workspace.count>0 || checked)
                                checked: WidgetPrefs.restoreWorkspace
                                onClicked: WidgetPrefs.save("restoreWorkspace",checked)
                            }
                            Hint {
                                text: WidgetPrefs.label("Сохраняются приложения, теги, мониторы и геометрия плавающих окон. При восстановлении отсутствующие программы открываются через их ярлыки. Документы и вкладки восстанавливает само приложение.",
                                    "Saves apps, tags, displays and floating window geometry. Missing apps open via their desktop entries. Reopening tabs and documents is up to each app.")
                            }
                            Hint {
                                color: win.accent
                                text: {
                                    if (WidgetPrefs.presenting) return "•••"
                                    if (workspace.running) return WidgetPrefs.label("Обработка…","Working…")
                                    const r = workspace.result
                                    if (r.status === "restored") return WidgetPrefs.label("Окон восстановлено · ","Windows restored · ")+r.placed+" / "+r.count
                                        +WidgetPrefs.label("    Запущено приложений · ","    Launched · ")+r.started
                                    if (r.status === "status" || r.status === "saved")
                                        return WidgetPrefs.label("Окон в снимке · ","Saved windows · ")+workspace.count
                                            +(r.apps?.length ? "   "+r.apps.join(" · ") : "")
                                    return ({"no-mango":WidgetPrefs.label("Нужен сеанс MangoWM","Requires MangoWM"),
                                        empty:WidgetPrefs.label("Нет доступных окон","No eligible windows"),
                                        busy:WidgetPrefs.label("Восстановление уже идёт","Restore already in progress"),
                                        cleared:WidgetPrefs.label("Снимок удалён","Snapshot deleted")})[r.status]
                                        || WidgetPrefs.label("Проверь доступ к MangoWM и файлу снимка","Check MangoWM and snapshot access")
                                }
                            }
                            Rectangle { Layout.fillWidth: true; implicitHeight: 1; color: win.line }
                            Section { objectName: "jump-terminal"; text: WidgetPrefs.label("Команды терминала", "Terminal commands") }
                            Process {
                                id: terminal
                                property var state: ({})
                                property string action: "status"
                                readonly property var choices: [5,10,30,60,120,300]
                                function update(op, seconds) {
                                    action = op
                                    exec(["python3","-I",Quickshell.shellPath("../base/scripts/terminal-notify.py"),op,String(seconds || 10)])
                                }
                                Component.onCompleted: update("status",10)
                                stdout: StdioCollector {
                                    onStreamFinished: {
                                        try { terminal.state = JSON.parse(text) }
                                        catch (e) { terminal.state = {error:"write"} }
                                    }
                                }
                            }
                            RowLayout {
                                Layout.fillWidth: true
                                Label {
                                    Layout.fillWidth: true
                                    text: WidgetPrefs.label("Уведомлять о завершении команд zsh от", "Notify when a zsh command runs for at least")
                                    wrapMode: Text.Wrap
                                }
                                Choice {
                                    id: terminalDelay
                                    objectName: "terminalDelay"
                                    implicitWidth: 106
                                    model: terminal.choices.map(n => n + WidgetPrefs.label(" с", " s"))
                                    currentIndex: terminal.choices.indexOf(terminal.state.seconds || 10)
                                    enabled: !terminal.running && !!terminal.state.installed
                                    onActivated: i => { if (terminal.state.active) terminal.update("enable",terminal.choices[i]) }
                                }
                                Action {
                                    objectName: "terminalToggle"
                                    enabled: !terminal.running && (!!terminal.state.installed || !!terminal.state.active)
                                    text: terminal.state.active ? WidgetPrefs.label("Отключить","Disable") : WidgetPrefs.label("Включить","Enable")
                                    onClicked: terminal.update(terminal.state.active ? "disable" : "enable",terminal.choices[terminalDelay.currentIndex])
                                }
                            }
                            Hint {
                                text: {
                                    const state = terminal.state
                                    if (state.error === "link") return WidgetPrefs.label("Символическая ссылка. Файл не изменён.", "Symbolic link. File left unchanged.")
                                    if (state.error === "changed") return WidgetPrefs.label("Блок Revelation изменён вручную. Проверь .zshrc.", "Revelation block was edited manually. Check .zshrc.")
                                    if (state.error) return WidgetPrefs.label("Не удалось настроить zsh.", "Could not configure zsh.")
                                    if (!state.installed) return WidgetPrefs.label("Сначала обнови оболочку.", "Update the shell first.")
                                    return (state.active ? WidgetPrefs.label("Включено для новых терминалов. ", "Enabled for new terminals. ")
                                        : WidgetPrefs.label("Включение добавит загрузку обработчика в ", "Enabling adds a hook to ") + state.file + ". ")
                                        + WidgetPrefs.label("В уведомлении только длительность и код выхода. При отключении блок удаляется.",
                                                            "Only the duration and exit code are shown. Disabling removes the block.")
                                }
                            }
                            Section { objectName: "jump-headphones"; text: WidgetPrefs.label("Наушники", "Headphones") }
                            SettingCheck {
                                objectName: "pauseHeadphones"
                                text: WidgetPrefs.label("Ставить воспроизведение на паузу при отключении наушников",
                                    "Pause playback when headphones disconnect")
                                checked: WidgetPrefs.values.pauseHeadphones === true
                                onClicked: WidgetPrefs.save("pauseHeadphones",checked)
                            }
                            Hint {
                                text: WidgetPrefs.label("Для плееров MPRIS. Пауза срабатывает и при переключении с наушников на динамики. Автозапуска при подключении нет.",
                                    "For MPRIS players. Switching from headphones to speakers also pauses playback. Reconnecting never resumes it.")
                            }
                            Section { objectName: "jump-privacy"; text: WidgetPrefs.label("Приватность","Privacy") }
                            SettingCheck {
                                objectName: "privacyIndicator"
                                checked: WidgetPrefs.privacyIndicator
                                text: WidgetPrefs.label("Индикатор микрофона, камеры и захвата экрана","Mic, camera and screen capture indicator")
                                onClicked: WidgetPrefs.save("privacyIndicator",checked)
                            }
                            Hint {
                                text: !WidgetPrefs.moduleAssigned("privacy")
                                    ? WidgetPrefs.label("Добавь «Доступ к устройствам» в редакторе бара.", "Move “Capture indicator” out of Hidden in the bar editor.")
                                    : WidgetPrefs.label("Нажми на индикатор в баре, чтобы узнать приложение. Доступны потоки PipeWire и открытые камеры V4L2. Прямые захваты экрана без PipeWire могут быть невидимы.",
                                        "Click the indicator to see apps. Includes PipeWire streams and open V4L2 cameras. Screen capture outside PipeWire may be invisible.")
                            }
                            Section { objectName: "jump-touchpad"; text: WidgetPrefs.label("Тачпад · MangoWM","Touchpad · MangoWM") }
                            Revelation.TouchpadSettings { theme: win; Layout.fillWidth: true }
                            Section { objectName: "jump-typing"; text: WidgetPrefs.label("Раскладка клавиатуры","Keyboard layout") }
                            SettingCheck {
                                objectName: "rememberLayout"
                                text: WidgetPrefs.label("Запоминать US / RU для каждого приложения","Remember US / RU per application")
                                checked: WidgetPrefs.rememberLayout
                                onClicked: WidgetPrefs.save("rememberLayout",checked)
                            }
                            Hint {
                                text: WidgetPrefs.label("Для MangoWM с двумя раскладками US и RU. Выбери язык в окне один раз. До выхода из сеанса он будет возвращаться при переключении приложений.",
                                                        "For MangoWM with US and RU layouts. Select a language in each app once. It follows the app for this session.")
                            }
                            Action {
                                objectName: "correctShortcut"
                                enabled: !correction.running && ["add","remove"].includes(correction.mode)
                                text: (correction.mode === "remove" ? WidgetPrefs.label("Убрать","Remove")
                                    : correction.mode === "bound" ? WidgetPrefs.label("Занято","In use")
                                    : WidgetPrefs.label("Добавить","Add")) + "  Super + Shift + X"
                                onClicked: correction.exec(["python3","-I",Quickshell.shellPath("brightness-keys.py"),correction.mode,"correction"])
                            }
                            Process {
                                id: correction
                                property string mode: ""
                                property bool wtype: false
                                property bool changed: false
                                command: ["python3","-I",Quickshell.shellPath("brightness-keys.py"),"status","correction"]
                                running: true
                                stdout: StdioCollector {
                                    onStreamFinished: {
                                        try {
                                            const data = JSON.parse(text)
                                            correction.mode = data.mode
                                            correction.wtype = !!data.wtype
                                            correction.changed = correction.changed || !!data.changed
                                        } catch (e) { correction.mode = "error" }
                                    }
                                }
                            }
                            Hint {
                                text: WidgetPrefs.label("Выдели строку в редакторе и нажми сочетание. Например, ghbdtn → привет. Требуется выделение Wayland PRIMARY. В терминале и для нескольких строк результат копируется.",
                                    "Select a line in an editor and press the shortcut. For example, руддщ → hello. Requires a Wayland PRIMARY selection. Terminal and multiline results are copied.")
                                    + (correction.wtype ? "" : WidgetPrefs.label("\nБез wtype доступно только копирование.","\nWithout wtype only copying is available."))
                                    + (correction.changed ? WidgetPrefs.label("\nПеречитай конфигурацию MangoWM или войди в сеанс заново.","\nReload MangoWM configuration or sign in again.") : "")
                                    + (["missing","error"].includes(correction.mode) ? WidgetPrefs.label("\nКонфигурация MangoWM недоступна.","\nMangoWM configuration unavailable.") : "")
                            }
                            Rectangle { Layout.fillWidth: true; implicitHeight: 1; color: win.line }
                            Section { objectName: "jump-activity"; text: WidgetPrefs.label("Время в приложениях","App activity") }
                            RowLayout {
                                Layout.fillWidth: true
                                SettingCheck {
                                    objectName: "activityTracking"
                                    checked: WidgetPrefs.activityTracking
                                    text: WidgetPrefs.label("Учитывать время в фокусе","Track time in focus")
                                    onClicked: WidgetPrefs.save("activityTracking", checked)
                                }
                                ToolAction {
                                    command: "activity"
                                    text: WidgetPrefs.label("Сегодня", "Today")
                                    visible: WidgetPrefs.activityTracking
                                }
                                ClearLog { journal: "activity" }
                            }
                            Hint {
                                text: WidgetPrefs.label(
                                    "Только за сегодня. В локальный файл попадают идентификаторы приложений и суммарное время. Учёт приостанавливается при блокировке, демонстрации экрана, максимальной экономии и после минуты бездействия.",
                                    "Today only. The local file contains app IDs and total time. Tracking pauses when locked, sharing the screen, using maximum saving or idle for one minute.")
                            }
                            Hint { visible: !!text; color: win.accent; text: win.toolMessage }
                        }
                    }
                    PageSlot {
                        number: 6
                        sourceComponent: SettingsPage {
                            retain: artSettings.busy
                            spacing: 12
                            SettingCheck {
                                objectName: "asciiEnabled"
                                text: WidgetPrefs.label("Включить ASCII в оболочке", "Enable ASCII in the shell")
                                checked: WidgetPrefs.asciiEnabled
                                onClicked: WidgetPrefs.save("asciiEnabled", checked)
                            }
                            Label {
                                Layout.fillWidth: true
                                wrapMode: Text.Wrap
                                color: win.muted
                                text: WidgetPrefs.label(
                                    "Общий выключатель сохраняет расположение виджетов и настройки эффектов. Выбор анимации панелей находится в разделе «Оформление». Обои и блокировка настраиваются отдельно.",
                                    "Switching off preserves your layout and effects. Choose panel animations under Appearance. Wallpaper and lock screen settings are independent.")
                            }
                            GridLayout {
                                Layout.fillWidth: true
                                columns: win.width < 730 ? 1 : 2
                                columnSpacing: 14
                                rowSpacing: 2
                                enabled: WidgetPrefs.asciiEnabled
                                Repeater {
                                    model: [
                                        ["asciiShell", WidgetPrefs.label("Терминальный стиль оболочки", "Terminal shell style")],
                                        ["asciiVolume", WidgetPrefs.label("Индикатор громкости", "Volume indicator")],
                                        ["asciiBrightness", WidgetPrefs.label("Индикатор яркости", "Brightness indicator")],
                                        ["asciiNotifications", WidgetPrefs.label("Уведомления с расшифровкой", "Decoding notifications")],
                                        ["asciiLauncher", WidgetPrefs.label("Терминальный лаунчер", "Terminal launcher")],
                                        ["asciiPower", WidgetPrefs.label("Меню питания с анимацией", "Animated power menu")],
                                        ["asciiArtwork", WidgetPrefs.label("Обложки в плеере", "Cover art in player")],
                                        ["asciiWebCovers", WidgetPrefs.label("Загружать обложки по HTTPS", "Download covers over HTTPS")],
                                        ["asciiBoot", WidgetPrefs.label("Заставка при запуске", "Startup animation")],
                                        ["asciiLowBattery", WidgetPrefs.label("Помехи в баре при заряде ≤ 20%", "Bar glitch at ≤ 20% battery")]
                                    ]
                                    SettingCheck {
                                        required property var modelData
                                        objectName: modelData[0]
                                        text: modelData[1]
                                        checked: WidgetPrefs.asciiSelected(modelData[0])
                                        onClicked: WidgetPrefs.save(modelData[0], checked)
                                    }
                                }
                            }
                            Section { objectName: "jump-interaction"; text: WidgetPrefs.label("Обои и заставка","Wallpaper and screensaver") }
                            SettingCheck {
                                objectName: "asciiMusic"
                                text: WidgetPrefs.label("Изменять яркость и плотность символов в такт музыке", "Pulse glyph brightness and density with music")
                                enabled: WidgetPrefs.asciiEnabled
                                checked: WidgetPrefs.asciiSelected("asciiMusic")
                                onClicked: WidgetPrefs.save("asciiMusic",checked)
                            }
                            SettingCheck {
                                objectName: "asciiClock"
                                text: WidgetPrefs.label("Часы из символов в центре обоев", "Clock formed by wallpaper glyphs")
                                enabled: WidgetPrefs.asciiEnabled
                                checked: WidgetPrefs.asciiSelected("asciiClock")
                                onClicked: WidgetPrefs.save("asciiClock",checked)
                            }
                            Action {
                                visible: !WidgetPrefs.asciiWallpaper
                                text: WidgetPrefs.label("Перейти к настройкам ASCII-обоев", "Open ASCII wallpaper settings")
                                onClicked: win.goTo("wallpaper")
                            }
                            SettingCheck {
                                objectName: "asciiRepel"
                                text: WidgetPrefs.label("Раздвигать символы вокруг курсора", "Displace glyphs around the pointer")
                                enabled: WidgetPrefs.asciiEnabled
                                checked: WidgetPrefs.asciiSelected("asciiRepel")
                                onClicked: WidgetPrefs.save("asciiRepel",checked)
                            }
                            SettingCheck {
                                objectName: "asciiTransition"
                                text: WidgetPrefs.label("Переход от обоев к заставке", "Transition from wallpaper to screensaver")
                                enabled: WidgetPrefs.asciiEnabled
                                checked: WidgetPrefs.asciiSelected("asciiTransition")
                                onClicked: WidgetPrefs.save("asciiTransition",checked)
                            }
                            Hint {
                                text: WidgetPrefs.label(
                                    "Для музыки, часов и реакции на курсор включи ASCII-обои в «Оформлении». Звук анализирует CAVA. В минимализме, при энергосбережении и трансляции эти эффекты на паузе. Переход работает с любыми обоями.",
                                    "Music, clock and pointer effects require ASCII wallpaper under Appearance. CAVA analyzes audio. The effects pause in minimal mode, power saving or screen sharing. The transition works with any wallpaper.")
                            }
                            Revelation.ArtSettings { id: artSettings; theme: win; Layout.fillWidth: true }
                            Section { text: WidgetPrefs.label("Запуск оболочки","Shell startup") }
                            SettingCheck {
                                objectName: "systemScan"
                                enabled: WidgetPrefs.ascii("asciiBoot")
                                checked: WidgetPrefs.values.systemScan === true
                                text: WidgetPrefs.label("Расширенный скан системы на заставке при входе", "Extended system scan on the startup screen")
                                onClicked: WidgetPrefs.save("systemScan",checked)
                            }
                            Flow {
                                Layout.fillWidth: true
                                spacing: 6
                                Action {
                                    text: WidgetPrefs.label("Показать заставку", "Preview startup")
                                    enabled: WidgetPrefs.ascii("asciiBoot") && !bootPreview.running
                                    onClicked: bootPreview.running = true
                                    Process {
                                        id: bootPreview
                                        command: ["qs", "-c", "kiroshi", "ipc", "call", "kiroshiAscii", "previewBoot"]
                                        onExited: code => asciiMessage.text = code === 0 ? "" : WidgetPrefs.label("Запусти обновлённую оболочку Revelation.", "Start the updated Revelation shell.")
                                    }
                                }
                                Action {
                                    text: {
                                        switch (brightnessKeys.mode) {
                                        case "remove": return WidgetPrefs.label("Убрать клавиши яркости Revelation", "Remove Revelation brightness keys")
                                        case "bound": return WidgetPrefs.label("Яркость уже настроена", "Brightness keys already assigned")
                                        case "tool": return WidgetPrefs.label("Нужен brightnessctl", "Install brightnessctl")
                                        default: return WidgetPrefs.label("Добавить клавиши яркости", "Add brightness keys")
                                        }
                                    }
                                    visible: !["missing","error"].includes(brightnessKeys.mode)
                                    enabled: !brightnessKeys.running && ["add","remove"].includes(brightnessKeys.mode)
                                    onClicked: brightnessKeys.exec(["python3", Quickshell.shellPath("brightness-keys.py"), brightnessKeys.mode])
                                    Process {
                                        id: brightnessKeys
                                        property string mode: "status"
                                        command: ["python3", Quickshell.shellPath("brightness-keys.py"), "status"]
                                        running: true
                                        stdout: StdioCollector {
                                            onStreamFinished: {
                                                const result = JSON.parse(text || "{}")
                                                brightnessKeys.mode = result.mode || "error"
                                                if (result.changed) asciiMessage.text = WidgetPrefs.label("Клавиши изменены. Перезагрузи конфигурацию MangoWM. ", "Keys updated. Reload your MangoWM configuration. ") + result.path
                                                if (result.mode === "error") asciiMessage.text = WidgetPrefs.label("Не удалось прочитать или обновить конфигурацию MangoWM.", "Could not read or update the MangoWM configuration.")
                                            }
                                        }
                                    }
                                }
                            }
                            Label {
                                Layout.fillWidth: true
                                visible: !!text
                                id: asciiMessage
                                wrapMode: Text.Wrap
                                color: win.muted
                            }
                            Section { text: WidgetPrefs.label("Редактор эффектов", "Effect editor") }
                            SettingCheck {
                                objectName: "asciiCustom"
                                enabled: WidgetPrefs.asciiEnabled
                                text: WidgetPrefs.label("Использовать мои параметры", "Use my settings")
                                checked: WidgetPrefs.values.asciiCustom !== false
                                onClicked: WidgetPrefs.save("asciiCustom", checked)
                            }
                            Rectangle {
                                Layout.fillWidth: true
                                implicitHeight: 158
                                visible: WidgetPrefs.asciiEnabled
                                color: WidgetPrefs.asciiShell ? theme.wal.blend(win.color, theme.rawAccent, 0.055) : win.surface
                                border.color: win.line
                                Revelation.AsciiCanvas {
                                    anchors.centerIn: parent
                                    width: Math.min(420,parent.width-24)
                                    height: parent.height-22
                                    kind: WidgetPrefs.asciiWidgets[Math.max(0,example.currentIndex)][0]
                                    demo: true
                                    objectName: "asciiPreview"
                                    moving: win.visible && !win.minimized
                                    foreground: theme.foreground
                                    accent: theme.rawAccent
                                    ink: WidgetPrefs.asciiCustom && /^#[a-f0-9]{6}$/i.test(tint.text) ? tint.text : accent
                                    symbols: WidgetPrefs.asciiCustom && WidgetPrefs.validSymbols(glyphInput.text)
                                        ? glyphInput.text : WidgetPrefs.asciiSymbols
                                    uptime: 25920
                                    weatherCode: 95
                                }
                            }
                            ColumnLayout {
                                enabled: WidgetPrefs.asciiCustom
                                Layout.fillWidth: true
                                spacing: 8
                                RowLayout {
                                    Label { Layout.fillWidth: true; text: WidgetPrefs.label("Пример", "Example") }
                                    Choice {
                                        id: example
                                        implicitWidth: 242
                                        currentIndex: 2
                                        model: WidgetPrefs.asciiWidgets.slice(0,5).map(item => item[1])
                                    }
                                }
                                RowLayout {
                                    Label { Layout.fillWidth: true; text: WidgetPrefs.label("Плотность", "Density") }
                                    Choice {
                                        objectName: "asciiDensity"
                                        model: ["75%", "100%", "125%"]
                                        currentIndex: [0.75,1,1.25].indexOf(WidgetPrefs.asciiDensity)
                                        onActivated: i => WidgetPrefs.save("asciiDensity",[0.75,1,1.25][i])
                                    }
                                }
                                RowLayout {
                                    Label { Layout.fillWidth: true; text: WidgetPrefs.label("Скорость", "Speed") }
                                    Choice {
                                        objectName: "asciiSpeed"
                                        model: ["0.5×", "1×", "1.5×", "2×"]
                                        currentIndex: [0.5,1,1.5,2].indexOf(WidgetPrefs.asciiSpeed)
                                        onActivated: i => WidgetPrefs.save("asciiSpeed",[0.5,1,1.5,2][i])
                                    }
                                }
                                Flow {
                                    Layout.fillWidth: true
                                    spacing: 6
                                    Repeater {
                                        model: [WidgetPrefs.defaultSymbols, ".:-=+*#%@", "░▒▓█", "⠂⠆⠖⠶⣶⣿", "01X#"]
                                        Action {
                                            required property string modelData
                                            text: modelData
                                            marked: WidgetPrefs.asciiSymbols === modelData
                                            onClicked: WidgetPrefs.save("asciiSymbols",modelData)
                                        }
                                    }
                                }
                                Label {
                                    Layout.fillWidth: true
                                    wrapMode: Text.Wrap
                                    color: win.muted
                                    text: WidgetPrefs.label("От 3 до 24 символов от светлых штрихов к сплошной заливке. Оставь цвет пустым для системной палитры.", "Use 3–24 glyphs, from sparse strokes to solid fill. Leave color empty for the system palette.")
                                }
                                RowLayout {
                                    AsciiField {
                                        id: glyphInput
                                        objectName: "asciiSymbols"
                                        Layout.fillWidth: true
                                        maximumLength: 24
                                        text: WidgetPrefs.asciiSymbols
                                        Accessible.name: WidgetPrefs.label("Символы", "Characters")
                                        onAccepted: if (applyStyle.enabled) applyStyle.clicked()
                                    }
                                    AsciiField {
                                        id: tint
                                        objectName: "asciiColor"
                                        Layout.preferredWidth: 114
                                        maximumLength: 7
                                        text: WidgetPrefs.asciiColor
                                        placeholderText: "#RRGGBB"
                                        Accessible.name: WidgetPrefs.label("Цвет ASCII", "ASCII color")
                                        onAccepted: if (applyStyle.enabled) applyStyle.clicked()
                                    }
                                    Action {
                                        id: applyStyle
                                        text: WidgetPrefs.label("Применить", "Apply")
                                        enabled: WidgetPrefs.validSymbols(glyphInput.text) && (!tint.text || /^#[a-f0-9]{6}$/i.test(tint.text))
                                        onClicked: WidgetPrefs.saveValues({asciiSymbols:glyphInput.text,asciiColor:tint.text})
                                    }
                                }
                                Label {
                                    visible: !applyStyle.enabled
                                    Layout.fillWidth: true
                                    color: win.accent
                                    wrapMode: Text.Wrap
                                    text: WidgetPrefs.label("Проверь символы без пробелов и формат цвета #RRGGBB.", "Check the glyphs (no spaces) and the #RRGGBB color.")
                                }
                                Action {
                                    text: WidgetPrefs.label("Сбросить параметры эффектов", "Reset effect settings")
                                    onClicked: WidgetPrefs.saveValues({asciiColor:"",asciiSymbols:WidgetPrefs.defaultSymbols,asciiSpeed:1,asciiDensity:1})
                                }
                            }
                        }
                    }
                    RowLayout {
                        visible: win.page === 5
                        Action {
                            text: WidgetPrefs.label("Модули бара","Bar modules")
                            marked: !win.panelEditor
                            onClicked: win.goTo("bar")
                        }
                        Action {
                            text: WidgetPrefs.label("Выпадающие панели","Drop-down panels")
                            marked: win.panelEditor
                            onClicked: win.goTo("panels")
                        }
                    }
                    Loader {
                        active: win.pagesReady && win.page === 5 && win.panelEditor
                        visible: active
                        Layout.fillWidth: true
                        sourceComponent: Revelation.PanelDesigner { theme: win }
                    }
                    PageSlot { number: 5; sourceComponent: BarPage {} }
                    component BarPage: SettingsPage {
                        id: barSettings
                        property string selectedKey: "clock"
                        readonly property var moduleKeys: Object.keys(WidgetPrefs.barNames)
                        readonly property var actions: [
                                ["",WidgetPrefs.label("По умолчанию","Default")],
                                ["off",WidgetPrefs.label("Без действия","No action")],
                                ["launcher",WidgetPrefs.label("Лаунчер","Launcher")],
                                ["calendar",WidgetPrefs.label("Календарь","Calendar")],
                                ["notifications",WidgetPrefs.label("Уведомления","Notifications")],
                                ["dnd",WidgetPrefs.label("Не беспокоить","Do not disturb")],
                                ["audio",WidgetPrefs.label("Микшер","Mixer")],
                                ["up",WidgetPrefs.label("Громче","Volume up")],
                                ["down",WidgetPrefs.label("Тише","Volume down")],
                                ["mute",WidgetPrefs.label("Выключить / включить звук","Toggle mute")],
                                ["mic",WidgetPrefs.label("Микрофон вкл. / выкл.","Toggle microphone")],
                                ["play",WidgetPrefs.label("Воспроизведение / пауза","Play / pause")],
                                ["previous",WidgetPrefs.label("Предыдущий трек","Previous track")],
                                ["next",WidgetPrefs.label("Следующий трек","Next track")],
                                ["media",WidgetPrefs.label("Плеер","Media player")],
                                ["wifi",WidgetPrefs.label("Панель Wi-Fi","Wi-Fi panel")],
                                ["bluetooth",WidgetPrefs.label("Панель Bluetooth","Bluetooth panel")],
                                ["layout",WidgetPrefs.label("Смена раскладки","Next keyboard layout")],
                                ["system",WidgetPrefs.label("Процессы","Processes")],
                                ["battery",WidgetPrefs.label("Батарея","Battery")],
                                ["capture",WidgetPrefs.label("Доступ к устройствам","Device access")],
                                ["timer",WidgetPrefs.label("Таймеры","Timers")],
                                ["wallpaper",WidgetPrefs.label("Обои","Wallpapers")],
                                ["random",WidgetPrefs.label("Случайные обои","Random wallpaper")],
                                ["minimal",WidgetPrefs.label("Переключить минимализм","Toggle minimalism")],
                                ["power",WidgetPrefs.label("Меню питания","Power menu")],
                                ["control",WidgetPrefs.label("Открыть Control","Open Control")]
                        ]
                        retain: listEditor.checked
                        spacing: 5
                        Revelation.BarPreview {
                            mouseLabel: mouseProbe.label
                            selectedKey: barSettings.selectedKey
                            onModuleChosen: key => barSettings.selectedKey = key
                            Layout.fillWidth: true
                            accent: win.accent
                            ink: win.ink
                            muted: win.muted
                            surface: win.surface
                            line: win.line
                            hoverColor: win.hoverColor
                            backgroundColor: win.color
                        }
                        Section { objectName: "jump-mousebattery"; text: WidgetPrefs.label("Заряд мыши · VXE R1 SE+","Mouse battery · VXE R1 SE+") }
                        Revelation.MouseCharge { id: mouseProbe }
                        RowLayout {
                            SettingCheck {
                                objectName: "mouseBatteryToggle"
                                Layout.fillWidth: true
                                text: WidgetPrefs.label("Показывать заряд мыши в баре","Show mouse battery in the bar")
                                checked: WidgetPrefs.moduleAssigned("mouseBattery")
                                onClicked: {
                                    const zone = checked ? 2 : 3
                                    const group = WidgetPrefs.barGroups[zone]
                                    const battery = group.indexOf("battery")
                                    WidgetPrefs.placeModule("mouseBattery",zone,battery >= 0 ? battery+1 : group.length)
                                }
                            }
                            Action {
                                objectName: "mouseBatteryProbe"
                                text: WidgetPrefs.label("Проверить","Check")
                                enabled: !mouseProbe.busy
                                onClicked: mouseProbe.read()
                            }
                        }
                        Hint {
                            text: mouseProbe.busy ? WidgetPrefs.label("Запрос заряда…","Querying battery…") : mouseProbe.message
                        }
                        Section { objectName: "jump-mouse"; text: WidgetPrefs.label("Действия мыши","Mouse actions") }
                        Hint { text: WidgetPrefs.label("Нажми на элемент в макете бара или выбери его в списке. Перетаскивание по-прежнему меняет положение.",
                                                       "Click a module in the preview or choose it below. Drag to change its position.") }
                        RowLayout {
                            Choice {
                                objectName: "mouseModule"
                                Layout.fillWidth: true
                                model: barSettings.moduleKeys.map(key => WidgetPrefs.barNames[key])
                                currentIndex: barSettings.moduleKeys.indexOf(barSettings.selectedKey)
                                onActivated: i => barSettings.selectedKey = barSettings.moduleKeys[i]
                            }
                            Action {
                                objectName: "mouseReset"
                                text: WidgetPrefs.label("Сбросить действия","Reset actions")
                                enabled: !!WidgetPrefs.barMouse[barSettings.selectedKey]
                                onClicked: WidgetPrefs.assignMouse(barSettings.selectedKey,"","")
                            }
                        }
                        Repeater {
                            model: WidgetPrefs.pointerInputs
                            RowLayout {
                                id: mapping
                                required property string modelData
                                required property int index
                                Label {
                                    Layout.fillWidth: true
                                    text: [WidgetPrefs.label("Левая кнопка","Left click"),WidgetPrefs.label("Правая кнопка","Right click"),
                                           WidgetPrefs.label("Средняя кнопка","Middle click"),WidgetPrefs.label("Прокрутка вверх","Scroll up"),
                                           WidgetPrefs.label("Прокрутка вниз","Scroll down")][mapping.index]
                                }
                                Choice {
                                    objectName: "mouse-" + mapping.modelData
                                    Layout.preferredWidth: Math.min(305,win.width*0.5)
                                    model: barSettings.actions.map(pair => pair[1])
                                    currentIndex: barSettings.actions.findIndex(pair => pair[0] ===
                                        (WidgetPrefs.barMouse[barSettings.selectedKey]?.[mapping.modelData] || ""))
                                    onActivated: i => WidgetPrefs.assignMouse(barSettings.selectedKey,mapping.modelData,barSettings.actions[i][0])
                                }
                            }
                        }
                        Rectangle { Layout.fillWidth: true; implicitHeight: 1; color: win.line }
                        SettingCheck {
                            text: WidgetPrefs.label("Показывать бар при наведении на край экрана", "Reveal the bar at the screen edge")
                            checked: WidgetPrefs.autoHideBar
                            onClicked: WidgetPrefs.save("autoHideBar", checked)
                        }
                        RowLayout {
                            Label { text: WidgetPrefs.label("Положение", "Position"); Layout.fillWidth: true }
                            Choice {
                                model: [WidgetPrefs.label("Сверху", "Top"), WidgetPrefs.label("Снизу", "Bottom")]
                                currentIndex: WidgetPrefs.values.barEdge === "bottom" ? 1 : 0
                                onActivated: i => WidgetPrefs.save("barEdge", i ? "bottom" : "top")
                            }
                        }
                        RowLayout {
                            Label { text: WidgetPrefs.label("Размер", "Size"); Layout.fillWidth: true }
                            Choice {
                                model: [WidgetPrefs.label("Компактный", "Compact"), WidgetPrefs.label("Обычный", "Standard"), WidgetPrefs.label("Просторный", "Spacious")]
                                currentIndex: ["compact", "classic", "spacious"].indexOf(WidgetPrefs.barStyle)
                                onActivated: i => WidgetPrefs.save("barStyle", ["compact", "classic", "spacious"][i])
                            }
                        }
                        RowLayout {
                            Label { text: WidgetPrefs.label("Форма", "Shape"); Layout.fillWidth: true }
                            Choice {
                                model: [WidgetPrefs.label("Полоса", "Strip"), WidgetPrefs.label("С рамкой", "Outlined"), WidgetPrefs.label("Скруглённая", "Rounded")]
                                currentIndex: ["flat", "outline", "rounded"].indexOf(WidgetPrefs.barFrame)
                                onActivated: i => WidgetPrefs.save("barFrame", ["flat", "outline", "rounded"][i])
                            }
                        }
                        Label {
                            visible: WidgetPrefs.minimalBar
                            text: WidgetPrefs.label("Минимализм скрывает дополнительные элементы.", "Minimal mode hides additional modules.")
                            color: win.muted
                        }
                        Section { text: WidgetPrefs.label("Показывать по необходимости", "Show only when needed") }
                        Repeater {
                            model: [["battery", WidgetPrefs.label("Батарея · при разряде до 20%", "Battery · at or below 20% while discharging")],
                                    ["mic", WidgetPrefs.label("Микрофон · во время записи", "Microphone · while recording")],
                                    ["updates", WidgetPrefs.label("Обновления · когда есть пакеты", "Updates · when packages are available")]]
                            SettingCheck {
                                required property var modelData
                                text: modelData[1]
                                checked: WidgetPrefs.conditional(modelData[0])
                                onClicked: WidgetPrefs.setConditional(modelData[0], checked)
                            }
                        }
                        Action {
                            id: listEditor
                            checkable: true
                            text: checked ? WidgetPrefs.label("Свернуть список", "Collapse list") : WidgetPrefs.label("Настроить списком", "Edit as list")
                        }
                        Repeater {
                            model: win.page === 5 && listEditor.checked ? 4 : 0
                            ColumnLayout {
                                id: group
                                required property int index
                                Layout.fillWidth: true
                                Section { text: WidgetPrefs.barZones[group.index] }
                                Repeater {
                                    model: WidgetPrefs.barGroups[group.index]
                                    RowLayout {
                                        id: moduleRow
                                        required property string modelData
                                        required property int index
                                        Layout.fillWidth: true
                                        Label { text: WidgetPrefs.barNames[moduleRow.modelData]; Layout.fillWidth: true }
                                        Choice {
                                            Accessible.name: WidgetPrefs.barNames[moduleRow.modelData]
                                            model: WidgetPrefs.barZones
                                            currentIndex: group.index
                                            onActivated: i => WidgetPrefs.moveModule(moduleRow.modelData, i, 0)
                                        }
                                        Action {
                                            text: "↑"
                                            Accessible.name: WidgetPrefs.label("Сдвинуть влево", "Move left")
                                            enabled: moduleRow.index > 0 && group.index < 3
                                            onClicked: WidgetPrefs.moveModule(moduleRow.modelData, group.index, -1)
                                        }
                                        Action {
                                            text: "↓"
                                            Accessible.name: WidgetPrefs.label("Сдвинуть вправо", "Move right")
                                            enabled: moduleRow.index + 1 < WidgetPrefs.barGroups[group.index].length && group.index < 3
                                            onClicked: WidgetPrefs.moveModule(moduleRow.modelData, group.index, 1)
                                        }
                                    }
                                }
                            }
                        }
                        Action {
                            text: WidgetPrefs.label("Вернуть исходное расположение", "Restore default layout")
                            onClicked: WidgetPrefs.save("barGroups", WidgetPrefs.barDefaults)
                        }
                    }
                    PageSlot { number: 0; sourceComponent: WidgetsPage {} }
                    component WidgetsPage: SettingsPage {
                        retain: widgetList.checked || city.text !== WidgetPrefs.weatherCity
                        RowLayout {
                            visible: !WidgetPrefs.asciiEnabled
                            Layout.fillWidth: true
                            Label {
                                Layout.fillWidth: true
                                wrapMode: Text.Wrap
                                color: win.muted
                                text: WidgetPrefs.label("ASCII выключен. Можно заранее расставить виджеты.", "ASCII is off. You can still arrange its widgets.")
                            }
                            Action {
                                text: WidgetPrefs.label("Включить ASCII", "Enable ASCII")
                                onClicked: WidgetPrefs.save("asciiEnabled",true)
                            }
                        }
                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 6
                            RowLayout {
                                Layout.fillWidth: true
                                Label { text: WidgetPrefs.label("Раскладка виджетов", "Widget layout") }
                                Choice {
                                    id: widgetOutput
                                    objectName: "widgetOutput"
                                    Layout.fillWidth: true
                                    Accessible.name: WidgetPrefs.label("Монитор для редактирования", "Screen to edit")
                                    readonly property var connected: Quickshell.screens.map(s => s.name).filter(Boolean)
                                    readonly property var names: [""].concat(connected,
                                        Object.keys(WidgetPrefs.monitorWidgets).filter(name => !connected.includes(name)))
                                    model: names.map(name => !name ? WidgetPrefs.label("Общая", "Shared") : name +
                                        (!connected.includes(name) ? WidgetPrefs.label(" · отключён", " · disconnected")
                                            : WidgetPrefs.hasLayout(name) ? WidgetPrefs.label(" · своя", " · custom")
                                            : WidgetPrefs.label(" · общая", " · shared")))
                                    currentIndex: Math.max(0,names.indexOf(WidgetPrefs.editorOutput))
                                    onNamesChanged: if (!names.includes(WidgetPrefs.editorOutput)) WidgetPrefs.editorOutput = ""
                                    onActivated: i => { WidgetPrefs.editorOutput = names[i] }
                                }
                            }
                            Hint {
                                text: WidgetPrefs.editorOutput
                                    ? WidgetPrefs.label("Изменения затронут только выбранный монитор.", "Edits affect this screen only.")
                                    : WidgetPrefs.label("Общая раскладка используется на всех мониторах без собственной настройки.",
                                        "Screens without a custom layout use the shared layout.")
                            }
                            SettingCheck {
                                objectName: "pauseCovered"
                                checked: WidgetPrefs.values.pauseCovered === true
                                text: WidgetPrefs.label("Приостанавливать виджеты под окнами MangoWM", "Pause widgets on screens covered by MangoWM windows")
                                onClicked: WidgetPrefs.save("pauseCovered",checked)
                            }
                        }
                        Revelation.WidgetPreview {
                            Layout.fillWidth: true
                            theme: win
                            viewport: scroll.contentItem
                        }
                        RowLayout {
                            Action {
                                id: widgetList
                                objectName: "widgetList"
                                checkable: true
                                text: checked ? WidgetPrefs.label("Свернуть список", "Collapse list") : WidgetPrefs.label("Настроить списком", "Edit as list")
                            }
                            Action {
                                enabled: !WidgetPrefs.editorOutput || WidgetPrefs.hasLayout(WidgetPrefs.editorOutput)
                                text: WidgetPrefs.editorOutput ? WidgetPrefs.label("Использовать общую", "Use shared layout")
                                    : WidgetPrefs.label("Вернуть исходное расположение", "Restore default layout")
                                onClicked: WidgetPrefs.resetWidgets()
                            }
                        }

                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 6
                            SettingCheck {
                                objectName: "edgeWave"
                                checked: WidgetPrefs.values.edgeWave === true
                                enabled: WidgetPrefs.asciiEnabled
                                text: WidgetPrefs.label("ASCII-эквалайзер вдоль нижнего края экрана", "Full-width ASCII equalizer at the bottom")
                                onClicked: WidgetPrefs.save("edgeWave", checked)
                            }
                            Hint {
                                visible: WidgetPrefs.values.edgeWave === true
                                text: WidgetPrefs.label("Появляется при воспроизведении звука. В минимализме и энергосбережении отключён.",
                                    "Visible during audio playback. Disabled in minimal and power-saving modes.")
                            }
                            RowLayout {
                                Layout.fillWidth: true
                                visible: WidgetPrefs.values.activity > 0
                                SettingCheck {
                                    checked: WidgetPrefs.activityTracking
                                    text: WidgetPrefs.label("Учитывать время в приложениях за сегодня", "Track app activity today")
                                    onClicked: WidgetPrefs.save("activityTracking", checked)
                                }
                                Action { text: WidgetPrefs.label("Подробнее","Details"); onClicked: win.page = 7 }
                            }
                            RowLayout {
                                visible: WidgetPrefs.values.processes > 0
                                Layout.fillWidth: true
                                Label {
                                    Layout.fillWidth: true
                                    wrapMode: Text.Wrap
                                    text: WidgetPrefs.label("Пять процессов с наибольшей нагрузкой","Rank the top five processes by")
                                }
                                Choice {
                                    objectName: "processSort"
                                    Accessible.name: WidgetPrefs.label("Сортировать процессы","Sort processes")
                                    model: [WidgetPrefs.label("ЦП","CPU"),WidgetPrefs.label("Память","Memory")]
                                    currentIndex: WidgetPrefs.processSort === "mem" ? 1 : 0
                                    onActivated: index => WidgetPrefs.save("processSort",index ? "mem" : "cpu")
                                }
                            }
                            RowLayout {
                                visible: WidgetPrefs.values.latency > 0
                                Layout.fillWidth: true
                                SettingCheck {
                                    objectName: "pingEnabled"
                                    checked: WidgetPrefs.pingEnabled
                                    text: WidgetPrefs.label("Пинг выбранного адреса каждые 5 с", "Ping the selected address every 5 s")
                                    onClicked: WidgetPrefs.save("pingEnabled", checked)
                                }
                                Choice {
                                    Accessible.name: WidgetPrefs.label("Адрес для пинга","Ping address")
                                    model: ["1.1.1.1","8.8.8.8","9.9.9.9"]
                                    currentIndex: model.indexOf(WidgetPrefs.pingHost)
                                    onActivated: index => WidgetPrefs.save("pingHost",model[index])
                                }
                            }
                            Hint {
                                visible: WidgetPrefs.values.latency > 0
                                text: WidgetPrefs.label("Потери за последние 30 запросов ICMP. В экономном режиме интервал 30 с. Скрытый виджет не отправляет запросы.",
                                    "Loss over the last 30 ICMP requests. Power saving uses a 30 s interval. Hidden widgets send no requests.")
                            }
                        }
                        ColumnLayout {
                            visible: (WidgetPrefs.values.artWeather > 0 || !!WidgetPrefs.weatherCity)
                            Layout.fillWidth: true
                            spacing: 6
                            RowLayout {
                                Label { text: WidgetPrefs.label("Погода", "Weather") }
                                AsciiField {
                                    id: city
                                    objectName: "weatherCity"
                                    Layout.fillWidth: true
                                    maximumLength: 80
                                    text: WidgetPrefs.weatherCity
                                    placeholderText: WidgetPrefs.label("Город для погоды", "Weather city")
                                    Accessible.name: placeholderText
                                    onAccepted: if (saveCity.enabled) saveCity.clicked()
                                }
                                Action {
                                    id: saveCity
                                    objectName: "saveWeatherCity"
                                    text: WidgetPrefs.label("Сохранить город", "Save city")
                                    enabled: city.text.trim() !== WidgetPrefs.weatherCity && city.text.trim().length !== 1
                                    onClicked: WidgetPrefs.save("weatherCity",city.text.trim())
                                }
                            }
                            Label {
                                Layout.fillWidth: true
                                wrapMode: Text.Wrap
                                color: win.muted
                                text: WidgetPrefs.label("Когда виджет виден, он передаёт указанный город в Open-Meteo. Чтобы остановить запросы, скрой виджет или очисти город и сохрани.", "The visible widget sends your chosen city to Open-Meteo. Hide it or clear and save the city to stop requests.")
                            }
                        }
                        Repeater {
                            model: widgetList.checked ? WidgetPrefs.catalog : []
                            RowLayout {
                                id: setting
                                required property var modelData
                                Layout.fillWidth: true
                                Label { Layout.fillWidth: true; text: setting.modelData[1]; elide: Text.ElideRight }
                                Choice {
                                    objectName: setting.modelData[0]
                                    Accessible.name: setting.modelData[1]
                                    implicitWidth: 192
                                    model: WidgetPrefs.positions
                                    currentIndex: model.length ? WidgetPrefs.position(setting.modelData) : -1
                                    onActivated: i => WidgetPrefs.placeWidget(setting.modelData[0], i, WidgetPrefs.widgetZones[i].length)
                                }
                            }
                        }
                    }
                    PageSlot { number: 1; sourceComponent: AppearancePage {} }
                    component AppearancePage: SettingsPage {
                        retain: !!paletteInput.text || !!paletteMessage.text || paletteWriter.running || fontPicker.checked || !!fontSearch.text
                        RowLayout {
                            Label { Layout.fillWidth: true; text: WidgetPrefs.label("Режим оболочки", "Shell mode") }
                            Choice {
                                Accessible.name: WidgetPrefs.label("Режим оболочки", "Shell mode")
                                model: [WidgetPrefs.label("Обычный", "Full"), WidgetPrefs.label("Минимализм", "Minimal")]
                                currentIndex: WidgetPrefs.minimalBar ? 1 : 0
                                onActivated: index => WidgetPrefs.save("minimalBar", index === 1)
                            }
                        }
                        SettingCheck {
                            objectName: "adaptivePalette"
                            text: WidgetPrefs.label("Тёплая палитра вечером", "Warm palette in the evening")
                            checked: WidgetPrefs.adaptivePalette
                            onClicked: WidgetPrefs.save("adaptivePalette",checked)
                        }
                        Hint {
                            visible: WidgetPrefs.adaptivePalette
                            text: WidgetPrefs.label("Плавный переход с 18 до 22 часов и возврат с 6 до 9 утра по местному времени.",
                                "Colors warm up from 18:00 to 22:00 and return to normal from 06:00 to 09:00 local time.")
                        }
                        RowLayout {
                            Layout.fillWidth: true
                            Label { Layout.fillWidth: true; text: WidgetPrefs.label("Затемнение за панелью","Dim behind panels") }
                            Choice {
                                objectName: "panelShade"
                                Accessible.name: WidgetPrefs.label("Затемнение за панелью","Dim behind panels")
                                model: [WidgetPrefs.label("Нет","Off"), "12%", "22%", "35%"]
                                currentIndex: [0,0.12,0.22,0.35].indexOf(WidgetPrefs.panelShade)
                                onActivated: index => WidgetPrefs.save("panelShade",[0,0.12,0.22,0.35][index])
                            }
                        }
                        RowLayout {
                            Layout.fillWidth: true
                            Section { objectName: "jump-motion"; text: WidgetPrefs.label("Анимация панелей", "Panel animations"); Layout.fillWidth: true }
                            SettingCheck {
                                objectName: "panelAnimations"
                                Layout.fillWidth: false
                                checked: WidgetPrefs.panelAnimations
                                text: checked ? WidgetPrefs.label("Включена", "Enabled") : WidgetPrefs.label("Выключена", "Disabled")
                                Accessible.name: WidgetPrefs.label("Анимация панелей", "Panel animations")
                                onClicked: WidgetPrefs.save("panelAnimations",checked)
                            }
                        }
                        GridLayout {
                            Layout.fillWidth: true
                            columns: win.width < 650 ? 1 : 2
                            columnSpacing: 20
                            rowSpacing: 10
                            ColumnLayout {
                                Layout.fillWidth: true
                                Layout.preferredWidth: 350
                                spacing: 9
                                enabled: WidgetPrefs.panelAnimations
                                opacity: enabled ? 1 : 0.52
                                RowLayout {
                                    Label { text: WidgetPrefs.label("Эффект", "Effect"); Layout.fillWidth: true }
                                    Choice {
                                        objectName: "panelStyle"
                                        Accessible.name: WidgetPrefs.label("Эффект панели", "Panel effect")
                                        implicitWidth: 202
                                        model: [WidgetPrefs.label("Сборка ASCII", "ASCII reveal"),
                                                WidgetPrefs.label("От края бара", "From the bar"),
                                                WidgetPrefs.label("Справа", "From the right"),
                                                WidgetPrefs.label("Проявление", "Fade"),
                                                WidgetPrefs.label("Масштаб", "Zoom"),
                                                WidgetPrefs.label("Разворачивание", "Unfold")]
                                        // ComboBox resets to zero when the label model is translated.
                                        currentIndex: model.length ? WidgetPrefs.panelStyles.indexOf(WidgetPrefs.panelStyle) : -1
                                        onActivated: i => WidgetPrefs.save("panelStyle",WidgetPrefs.panelStyles[i])
                                    }
                                }
                                RowLayout {
                                    Label { text: WidgetPrefs.label("Скорость", "Speed"); Layout.fillWidth: true }
                                    Label {
                                        color: win.muted
                                        visible: WidgetPrefs.panelEffect !== "none"
                                        text: WidgetPrefs.panelDuration(WidgetPrefs.panelEffect, panelSpeed.value) + WidgetPrefs.label(" мс", " ms")
                                    }
                                    Label {
                                        Layout.preferredWidth: 55
                                        horizontalAlignment: Text.AlignRight
                                        text: panelSpeed.value.toLocaleString(WidgetPrefs.locale, "f",
                                            Number.isInteger(panelSpeed.value) ? 0 : Number.isInteger(panelSpeed.value*2) ? 1 : 2) + "×"
                                        color: win.accent
                                        font.bold: true
                                    }
                                }
                                C.Slider {
                                    id: panelSpeed
                                    objectName: "panelSpeed"
                                    Accessible.name: WidgetPrefs.label("Скорость анимации панелей", "Panel animation speed")
                                    Layout.fillWidth: true
                                    from: 0.5
                                    to: 3
                                    stepSize: 0.25
                                    snapMode: C.Slider.SnapAlways
                                    value: WidgetPrefs.panelSpeed
                                    // Save once on release, including when using arrow keys.
                                    property bool edited: false
                                    function commit() {
                                        if (!edited || pressed) return
                                        edited = false
                                        if (value !== WidgetPrefs.panelSpeed)
                                            WidgetPrefs.save("panelSpeed", value)
                                    }
                                    onMoved: { edited = true; commit() }
                                    onPressedChanged: if (!pressed) commit()
                                    padding: 2
                                    implicitHeight: 24
                                    background: Rectangle {
                                        x: panelSpeed.leftPadding
                                        y: Math.round((panelSpeed.height-height)/2)
                                        height: 4; width: panelSpeed.availableWidth
                                        color: win.line
                                        Rectangle { width: parent.width*panelSpeed.visualPosition; height: parent.height; color: win.accent }
                                    }
                                    handle: Rectangle {
                                        x: panelSpeed.leftPadding + panelSpeed.visualPosition * (panelSpeed.availableWidth-width)
                                        y: Math.round((panelSpeed.height-height)/2)
                                        width: 12; height: 18
                                        color: panelSpeed.pressed ? win.ink : win.accent
                                        border.color: panelSpeed.visualFocus ? win.ink : win.accent
                                    }
                                }
                                RowLayout {
                                    Action {
                                        objectName: "replayPanel"
                                        text: WidgetPrefs.label("Повторить", "Replay")
                                        enabled: WidgetPrefs.panelEffect !== "none"
                                        onClicked: panelPreview.replay()
                                    }
                                    Action {
                                        objectName: "resetPanelSpeed"
                                        text: WidgetPrefs.label("Скорость 1×", "Speed 1×")
                                        enabled: WidgetPrefs.panelSpeed !== 1
                                        onClicked: WidgetPrefs.save("panelSpeed",1)
                                    }
                                }
                            }
                            Revelation.PanelPreview {
                                id: panelPreview
                                Layout.fillWidth: true
                                Layout.preferredWidth: 306
                                theme: win
                            }
                        }
                        Label {
                            Layout.fillWidth: true
                            color: win.muted
                            wrapMode: Text.Wrap
                            text: !WidgetPrefs.panelAnimations
                                ? WidgetPrefs.label("Панели открываются и закрываются сразу. Эффект и скорость сохранены.", "Panels open and close instantly. Your effect and speed are saved.")
                                : WidgetPrefs.savingPower
                                ? WidgetPrefs.label("Энергосбережение временно отключило анимацию панелей.", "Power saving temporarily disables panel animations.")
                                : WidgetPrefs.panelStyle === "ascii" && !WidgetPrefs.asciiEnabled
                                ? WidgetPrefs.label("ASCII выключен. Пока панели выезжают от края бара.", "ASCII is off. Panels slide from the bar for now.")
                                : WidgetPrefs.label("Применяется к меню бара и лаунчеру. Нажми на пример, чтобы повторить.", "Applies to bar menus and the launcher. Click the preview to replay.")
                        }
                        Rectangle { Layout.fillWidth: true; implicitHeight: 1; color: win.line }
                        Revelation.KeyboardLighting { theme: win; Layout.fillWidth: true }
                        Rectangle { Layout.fillWidth: true; implicitHeight: 1; color: win.line }
                        RowLayout {
                            Layout.fillWidth: true
                            Label { objectName: "jump-font"; text: WidgetPrefs.label("Шрифт интерфейса", "Interface font") }
                            Action {
                                id: fontPicker
                                Layout.fillWidth: true
                                Layout.minimumWidth: 100
                                checkable: true
                                text: WidgetPrefs.interfaceFont + (checked ? "  ▴" : "  ▾")
                                onCheckedChanged: {
                                    fontSearch.clear()
                                    if (checked) fontSearch.forceActiveFocus()
                                }
                            }
                            Action {
                                text: WidgetPrefs.label("По умолчанию", "Default")
                                onClicked: {
                                    WidgetPrefs.save("interfaceFont", "")
                                    fontPicker.checked = false
                                }
                            }
                        }
                        ColumnLayout {
                            visible: fontPicker.checked
                            Layout.fillWidth: true
                            C.TextField {
                                id: fontSearch
                                Layout.fillWidth: true
                                placeholderText: WidgetPrefs.label("Поиск по названию шрифта", "Search fonts by name")
                                font.family: WidgetPrefs.defaultFont
                                color: win.ink
                                placeholderTextColor: win.muted
                                selectionColor: win.accent
                                selectedTextColor: win.color
                                background: Rectangle { color: win.surface; border.color: win.accent }
                                Keys.onEscapePressed: fontPicker.checked = false
                                onTextChanged: fonts.positionViewAtBeginning()
                            }
                            ListView {
                                id: fonts
                                Layout.fillWidth: true
                                Layout.preferredHeight: 196
                                clip: true
                                model: {
                                    if (!fontPicker.checked) return []
                                    const query = fontSearch.text.trim().toLowerCase()
                                    return WidgetPrefs.installedFonts.filter(name => name.toLowerCase().includes(query))
                                }
                                C.ScrollBar.vertical: C.ScrollBar {}
                                Label {
                                    anchors.centerIn: parent
                                    visible: !fonts.count
                                    text: WidgetPrefs.label("Шрифты не найдены", "No matching fonts")
                                }
                                delegate: C.ItemDelegate {
                                    id: fontRow
                                    required property string modelData
                                    width: fonts.width - 14
                                    height: 39
                                    highlighted: WidgetPrefs.interfaceFont === modelData
                                    background: Rectangle {
                                        color: fontRow.hovered || fontRow.visualFocus ? win.hoverColor : win.surface
                                        border.color: fontRow.highlighted ? win.accent : win.line
                                    }
                                    contentItem: RowLayout {
                                        Label {
                                            Layout.fillWidth: true
                                            Layout.preferredWidth: 1
                                            elide: Text.ElideRight
                                            text: fontRow.modelData
                                            font.family: WidgetPrefs.defaultFont
                                            color: fontRow.highlighted ? win.accent : win.ink
                                        }
                                        Label {
                                            Layout.fillWidth: true
                                            Layout.preferredWidth: 1
                                            elide: Text.ElideRight
                                            text: "Revelation · Aa 012345"
                                            font.family: fontRow.modelData
                                            font.pixelSize: 16
                                        }
                                    }
                                    onClicked: {
                                        WidgetPrefs.save("interfaceFont", modelData)
                                        fontPicker.checked = false
                                    }
                                }
                            }
                        }

                        RowLayout {
                            Layout.fillWidth: true
                            Section { objectName: "jump-borders"; text: WidgetPrefs.label("Рамки окон MangoWM", "MangoWM window borders"); Layout.fillWidth: true }
                            SettingCheck {
                                objectName: "customBorders"
                                Layout.fillWidth: false
                                text: WidgetPrefs.label("Настроить","Customize")
                                checked: WidgetPrefs.customBorders
                                onClicked: WidgetPrefs.save("customBorders",checked)
                            }
                        }
                        Loader {
                            Layout.fillWidth: true
                            active: win.page === 1 && WidgetPrefs.customBorders
                            visible: active
                            sourceComponent: ColumnLayout {
                                id: designer
                                readonly property color focusInk: WidgetPrefs.borderColor("borderActive") || theme.rawAccent
                                readonly property color inactiveInk: WidgetPrefs.borderColor("borderInactive")
                                    || theme.wal.blend(win.color,theme.rawAccent,0.42)
                                spacing: 10
                                Rectangle {
                                    Layout.fillWidth: true
                                    implicitHeight: 114
                                    color: win.surface
                                    Row {
                                        anchors.fill: parent
                                        anchors.margins: 14
                                        spacing: 20
                                        Repeater {
                                            model: 2
                                            Rectangle {
                                                id: framePreview
                                                required property int index
                                                readonly property color edge: index ? designer.inactiveInk : designer.focusInk
                                                width: (parent.width-20)/2
                                                height: parent.height
                                                color: win.color
                                                border.width: WidgetPrefs.borderWidth
                                                border.color: Qt.rgba(edge.r,edge.g,edge.b,WidgetPrefs.borderOpacity)
                                                Label {
                                                    anchors.centerIn: parent
                                                    width: parent.width-40
                                                    elide: Text.ElideRight
                                                    horizontalAlignment: Text.AlignHCenter
                                                    color: framePreview.index ? win.muted : win.ink
                                                    text: framePreview.index ? WidgetPrefs.label("Вне фокуса","Inactive") : WidgetPrefs.label("Активное окно","Focused")
                                                }
                                                Repeater {
                                                    model: !framePreview.index && WidgetPrefs.borderWidth ? 4 : 0
                                                    Revelation.FrameMark {
                                                        required property int index
                                                        rotation: index*90
                                                        x: index === 1 || index === 2 ? parent.width-width : 0
                                                        y: index >= 2 ? parent.height-height : 0
                                                        style: WidgetPrefs.borderCorners
                                                        ink: theme.wal.blend(framePreview.edge,win.ink,0.36)
                                                        opacity: WidgetPrefs.borderOpacity
                                                        stroke: Math.max(2,Math.min(5,WidgetPrefs.borderWidth+1))
                                                    }
                                                }
                                            }
                                        }
                                    }
                                }
                                GridLayout {
                                    Layout.fillWidth: true
                                    columns: win.width < 680 ? 2 : 4
                                    rowSpacing: 8
                                    columnSpacing: 12
                                    Label { text: WidgetPrefs.label("Толщина","Width") }
                                    Choice {
                                        Layout.fillWidth: true
                                        Accessible.name: WidgetPrefs.label("Толщина рамки","Border width")
                                        model: Array.from({length:13},(_,i) => i + WidgetPrefs.label(" пкс"," px"))
                                        currentIndex: WidgetPrefs.borderWidth
                                        onActivated: index => WidgetPrefs.save("borderWidth", index)
                                    }
                                    Label { text: WidgetPrefs.label("Непрозрачность","Opacity") }
                                    Choice {
                                        Layout.fillWidth: true
                                        Accessible.name: WidgetPrefs.label("Непрозрачность рамки","Border opacity")
                                        model: ["25%","50%","75%","100%"]
                                        currentIndex: WidgetPrefs.borderOpacity*4-1
                                        onActivated: index => WidgetPrefs.save("borderOpacity", (index+1)/4)
                                    }
                                    Label { text: WidgetPrefs.label("Уголки","Corners") }
                                    Choice {
                                        Layout.fillWidth: true
                                        Accessible.name: WidgetPrefs.label("Уголки рамки","Frame corners")
                                        model: [WidgetPrefs.label("Нет","None"), WidgetPrefs.label("Скобки","Brackets"), WidgetPrefs.label("Кресты","Crosses")]
                                        currentIndex: ["","square","cross"].indexOf(WidgetPrefs.borderCorners)
                                        onActivated: index => WidgetPrefs.save("borderCorners", ["","square","cross"][index])
                                    }
                                }
                                Repeater {
                                    model: ["borderActive","borderInactive"]
                                    RowLayout {
                                        id: borderLine
                                        required property string modelData
                                        required property int index
                                        Layout.fillWidth: true
                                        Label {
                                            Layout.fillWidth: true
                                            text: borderLine.index ? WidgetPrefs.label("Вне фокуса","Inactive") : WidgetPrefs.label("В фокусе","Focused")
                                        }
                                        Rectangle {
                                            implicitWidth: 38; implicitHeight: 28
                                            color: borderLine.index ? designer.inactiveInk : designer.focusInk
                                            border.color: win.ink
                                            HoverHandler { cursorShape: Qt.PointingHandCursor }
                                            TapHandler { onTapped: { colorPicker.selectedColor = parent.color; colorPicker.open() } }
                                            Dialogs.ColorDialog {
                                                id: colorPicker
                                                title: WidgetPrefs.label("Цвет рамки","Border color")
                                                onAccepted: WidgetPrefs.save(borderLine.modelData,selectedColor.toString())
                                            }
                                        }
                                        AsciiField {
                                            id: hex
                                            Layout.preferredWidth: 104
                                            maximumLength: 7
                                            placeholderText: "#RRGGBB"
                                            Accessible.name: borderLine.index ? WidgetPrefs.label("Цвет вне фокуса","Inactive color") : WidgetPrefs.label("Цвет в фокусе","Active color")
                                            text: WidgetPrefs.borderColor(borderLine.modelData)
                                            color: acceptableInput ? win.ink : "#ff8877"
                                            validator: RegularExpressionValidator { regularExpression: /^(#[A-Fa-f0-9]{6})?$/ }
                                            onEditingFinished: if (acceptableInput) WidgetPrefs.save(borderLine.modelData,text)
                                        }
                                        Action {
                                            text: WidgetPrefs.label("Палитра","Palette")
                                            onClicked: {
                                                WidgetPrefs.save(borderLine.modelData,"")
                                                hex.text = Qt.binding(() => WidgetPrefs.borderColor(borderLine.modelData))
                                            }
                                        }
                                    }
                                }
                                Hint {
                                    text: WidgetPrefs.label("Пустое поле берёт цвет из палитры. Уголки видны у активного окна и скрываются в минимализме и энергосбережении.",
                                        "Empty fields follow the palette. Corners appear on the focused window outside minimal and power-saving modes.")
                                }
                            }
                        }
                        RowLayout {
                            Layout.fillWidth: true
                            Section { objectName: "jump-wallpaper"; text: WidgetPrefs.label("Обои", "Wallpaper"); Layout.fillWidth: true }
                            SettingCheck {
                                objectName: "asciiWallpaper"
                                text: "ASCII"
                                Layout.fillWidth: false
                                Accessible.name: WidgetPrefs.label("Обои ASCII", "ASCII wallpaper")
                                checked: WidgetPrefs.asciiWallpaper
                                onClicked: WidgetPrefs.save("asciiWallpaper", checked)
                            }
                        }
                        GridLayout {
                            Layout.fillWidth: true
                            columns: win.width < 620 ? 1 : 2
                            columnSpacing: 20
                            rowSpacing: 10
                            visible: WidgetPrefs.asciiWallpaper
                            ColumnLayout {
                                Layout.fillWidth: true
                                spacing: 10
                                RowLayout {
                                    Layout.fillWidth: true
                                    Label { text: WidgetPrefs.label("Стиль", "Style"); Layout.fillWidth: true }
                                    Choice {
                                        id: wallpaperStylePicker
                                        objectName: "asciiWallpaperStyle"
                                        hoverEnabled: true
                                        Accessible.name: WidgetPrefs.label("Стиль ASCII", "ASCII style")
                                        model: WidgetPrefs.wallpaperStyleNames
                                        currentIndex: model.length ? WidgetPrefs.wallpaperStyles.indexOf(WidgetPrefs.asciiWallpaperStyle) : -1
                                        onActivated: i => WidgetPrefs.save("asciiWallpaperStyle", WidgetPrefs.wallpaperStyles[i])
                                    }
                                }
                                RowLayout {
                                    Layout.fillWidth: true
                                    Label { text: WidgetPrefs.label("Размер знаков", "Glyph size"); Layout.fillWidth: true }
                                    Choice {
                                        objectName: "asciiWallpaperSize"
                                        Accessible.name: WidgetPrefs.label("Размер знаков", "Glyph size")
                                        model: WidgetPrefs.wallpaperSizeNames
                                        currentIndex: model.length ? WidgetPrefs.wallpaperSizes.indexOf(WidgetPrefs.asciiWallpaperSize) : -1
                                        onActivated: i => WidgetPrefs.save("asciiWallpaperSize", WidgetPrefs.wallpaperSizes[i])
                                    }
                                }
                            }
                            Loader {
                                active: win.page === 1 && WidgetPrefs.asciiWallpaper
                                Layout.alignment: Qt.AlignHCenter
                                sourceComponent: Revelation.WallpaperPreview {
                                    id: wallPreview
                                    objectName: "asciiWallpaperPreview"
                                    highlightedStyle: wallpaperStylePicker.popup.visible ? wallpaperStylePicker.highlightedIndex : -1
                                    readonly property string stateDir: (Quickshell.env("XDG_STATE_HOME")
                                        || Quickshell.env("HOME") + "/.local/state") + "/kiroshi/"
                                    script: Quickshell.shellPath("../quickshell/wallpaper-render.sh")
                                    color: win.surface
                                    border.color: win.line
                                    textColor: win.muted
                                    imagePath: ""
                                    effect: "none"
                                    strength: 0
                                    FileView {
                                        path: wallPreview.stateDir + "wallpaper"
                                        printErrors: false
                                        watchChanges: true
                                        onFileChanged: reload()
                                        onLoaded: wallPreview.imagePath = text().trim()
                                    }
                                    FileView {
                                        path: wallPreview.stateDir + "wallpaper-filter"
                                        printErrors: false
                                        watchChanges: true
                                        onFileChanged: reload()
                                        onLoaded: {
                                            const fields = text().trim().split(/\s+/)
                                            if (fields.length < 2) return
                                            wallPreview.effect = fields[0]
                                            wallPreview.strength = Number(fields[1])
                                        }
                                    }
                                }
                            }
                        }
                        SettingCheck {
                            text: WidgetPrefs.label("Менять обои случайным образом каждые 10 минут", "Change to a random wallpaper every 10 minutes")
                            checked: WidgetPrefs.values.rotateWallpaper === true
                            onClicked: WidgetPrefs.save("rotateWallpaper", checked)
                        }
                        Hint {
                            visible: WidgetPrefs.maximumSaving && WidgetPrefs.values.rotateWallpaper === true
                            text: WidgetPrefs.label("Смена обоев приостановлена на время максимальной экономии.",
                                                    "Wallpaper rotation is paused during maximum saving.")
                        }
                        Section { objectName: "jump-palettes"; text: WidgetPrefs.label("Кастомные палитры", "Custom palettes") }
                        Label {
                            Layout.fillWidth: true
                            wrapMode: Text.Wrap
                            text: WidgetPrefs.label("Вставь название первой строкой, затем color0–color15 с HEX. Значения RGB после HEX необязательны.", "Paste the name on the first line, then color0–color15 in HEX. RGB values are optional.")
                        }
                        C.TextArea {
                            font.family: win.mono
                            selectionColor: win.accent
                            selectedTextColor: win.color
                            id: paletteInput
                            Layout.fillWidth: true
                            placeholderText: WidgetPrefs.label("Название палитры\ncolor0   #381b66   56,27,102\n…", "Palette name\ncolor0   #381b66   56,27,102\n…")
                            color: win.ink
                            placeholderTextColor: win.muted
                            selectByMouse: true
                            background: Rectangle { color: win.surface; border.color: paletteInput.activeFocus ? win.accent : win.line }
                        }
                        Action {
                            text: WidgetPrefs.label("Добавить палитру", "Add palette")
                            enabled: !!paletteInput.text.trim() && !paletteWriter.running
                            onClicked: {
                                paletteMessage.text = ""
                                paletteWriter.exec(["python3", Quickshell.shellPath("../base/scripts/custom-palettes.py"), "add", paletteInput.text])
                            }
                        }
                        Label {
                            id: paletteMessage
                            Connections {
                                target: WidgetPrefs
                                function onLanguageChanged() { paletteMessage.text = "" }
                            }
                            Layout.fillWidth: true
                            visible: !!text
                            wrapMode: Text.Wrap
                        }
                        Process {
                            id: paletteWriter
                            environment: ({KIROSHI_LANGUAGE: WidgetPrefs.language})
                            stderr: SplitParser { onRead: line => paletteMessage.text = line }
                            onExited: code => {
                                if (code === 0) {
                                    paletteInput.clear()
                                    paletteMessage.text = WidgetPrefs.label("Палитра добавлена в меню обоев → Кастомные", "Palette added to Wallpapers → Custom")
                                } else if (!paletteMessage.text) paletteMessage.text = WidgetPrefs.label("Не удалось сохранить палитру", "Could not save palette")
                            }
                        }
                        Label { text: WidgetPrefs.label("Акцент оболочки", "Shell accent"); color: win.muted }
                        GridLayout {
                            columns: win.width < 520 ? 2 : 3
                            Repeater {
                                model: [[WidgetPrefs.label("Из обоев", "From wallpaper"),""],[WidgetPrefs.label("Бирюза", "Turquoise"),"#69c9b5"],[WidgetPrefs.label("Латунь", "Brass"),"#c69b62"],[WidgetPrefs.label("Сталь", "Steel"),"#879cb6"],[WidgetPrefs.label("Аметист", "Amethyst"),"#ac87bd"]]
                                Action {
                                    required property var modelData
                                    text: modelData[0]
                                    marked: WidgetPrefs.accent === modelData[1]
                                    leftPadding: 30
                                    Rectangle {
                                        x: 12; anchors.verticalCenter: parent.verticalCenter
                                        width: 9; height: 9; radius: 0
                                        color: parent.modelData[1] || theme.paletteAccent
                                        border.color: win.line
                                    }
                                    onClicked: WidgetPrefs.save("accent",modelData[1])
                                }
                            }
                        }
                        RowLayout {
                            Label { text: WidgetPrefs.label("Непрозрачность фона", "Background opacity"); Layout.fillWidth: true }
                            Choice {
                                model: ["60%","80%","100%"]
                                currentIndex: [0.6,0.8,1].indexOf(WidgetPrefs.opacity)
                                onActivated: i => WidgetPrefs.save("opacity",[0.6,0.8,1][i])
                            }
                        }
                        Rectangle {
                            Layout.fillWidth: true
                            implicitHeight: 92; radius: 0
                            color: Qt.rgba(win.surface.r,win.surface.g,win.surface.b,WidgetPrefs.opacity)
                            Column {
                                anchors { left: parent.left; verticalCenter: parent.verticalCenter; leftMargin: 16 }
                                spacing: 5
                                Label { text: WidgetPrefs.label("Пример виджета", "Widget preview"); font.pixelSize: 12; color: win.muted }
                                Label { text: "CPU   ▁▂▅▃▇▆▄▂▁▃▆▃"; font.family: win.mono; font.pixelSize: 19; color: win.accent }
                            }
                        }
                    }
                    PageSlot { number: 2; sourceComponent: ShellPage {} }
                    component ShellPage: SettingsPage {
                        retain: fullBackup.busy || !!fullBackup.file || !!fullBackup.message
                        SettingCheck {
                            objectName: "jump-safety"
                            enabled: !guard.busy && !guard.pending
                            text: WidgetPrefs.label("Безопасное применение оформления · 15 секунд", "Safe appearance changes · 15 seconds")
                            checked: WidgetPrefs.values.safeSettings === true
                            onClicked: WidgetPrefs.save("safeSettings",checked)
                        }
                        Hint {
                            text: WidgetPrefs.label("Проверяй изменения бара, виджетов и оформления в Control. Без подтверждения за 15 секунд вернётся прежний вид, даже если закрыть Control. Нужна запущенная оболочка. При зависании возможен её перезапуск.",
                                "Preview bar, widget and appearance changes in Control. They revert after 15 seconds unless confirmed, even if you close Control. The shell must be running and may restart if unresponsive.")
                        }
                        Label {
                            Layout.fillWidth: true
                            wrapMode: Text.Wrap
                            text: WidgetPrefs.label("Первая установка добавит оболочку в каталог Quickshell. В существующем профиле обновятся виджеты, настройки оформления и форма установленного локскрина.", "The installer adds the shell to your Quickshell directory. For an existing profile it updates widgets, appearance settings and the installed lock screen.")
                            color: win.muted
                        }
                        RowLayout {
                            Action {
                                text: installer.running ? WidgetPrefs.label("Устанавливается…", "Installing…") : WidgetPrefs.label("Установить / обновить", "Install / update")
                                marked: true
                                enabled: !installer.running && !launch.running
                                onClicked: { win.status=""; win.details=""; installer.running=true }
                            }
                            Action {
                                text: WidgetPrefs.label("Запустить", "Launch")
                                enabled: !installer.running && !launch.running
                                onClicked: launch.running=true
                            }
                        }
                        Section { objectName: "jump-archive"; text: WidgetPrefs.label("Архив рабочего стола", "Desktop archive") }
                        Revelation.DesktopArchive {
                            id: fullBackup
                            Layout.fillWidth: true
                            theme: win
                            enabled: !guard.pending && !guard.busy && !backupJob.running && !WidgetPrefs.presenting
                        }
                        Section { objectName: "jump-backup"; text: WidgetPrefs.label("Резервная копия", "Backup") }
                        RowLayout {
                            enabled: !backupJob.running && !fullBackup.busy && !guard.pending && !guard.busy
                            Action {
                                text: WidgetPrefs.label("Сохранить настройки…", "Save settings…")
                                onClicked: { backupDialog.fileMode = Dialogs.FileDialog.SaveFile; backupDialog.open() }
                            }
                            Action {
                                text: WidgetPrefs.label("Восстановить из файла…", "Restore from file…")
                                onClicked: { backupDialog.fileMode = Dialogs.FileDialog.OpenFile; backupDialog.open() }
                            }
                        }
                        Repeater {
                            model: Object.keys(win.backupSections)
                            SettingCheck {
                                required property string modelData
                                checked: win.chosenSections.includes(modelData)
                                text: win.sectionNames[modelData]
                                    + (win.backupSections[modelData] ? " · " + win.backupSections[modelData] : WidgetPrefs.label(" · по умолчанию", " · default"))
                                onClicked: win.chosenSections = checked ? win.chosenSections.concat([modelData])
                                                                       : win.chosenSections.filter(k => k !== modelData)
                            }
                        }
                        Action {
                            text: WidgetPrefs.label("Восстановить выбранное", "Restore selected")
                            visible: Object.keys(win.backupSections).length > 0
                            enabled: !backupJob.running && !fullBackup.busy && !guard.pending && !guard.busy && win.chosenSections.length > 0
                            onClicked: win.runBackup("restore", win.backupUrl)
                        }
                        Label { Layout.fillWidth: true; wrapMode: Text.Wrap; visible: !!text; text: win.backupMessage }
                        Label { text: win.status; visible: !!text; color: win.accent }
                        Label {
                            Layout.fillWidth: true
                            visible: !!text
                            wrapMode: Text.WrapAnywhere
                            text: win.details.trim()
                            font.family: win.mono
                            font.pixelSize: 11
                            color: win.muted
                        }
                    }
                    PageSlot { number: 3; sourceComponent: PowerPage {} }
                    component PowerPage: SettingsPage {
                        retain: forecastTime.text !== WidgetPrefs.batteryTarget
                        SettingCheck {
                            text: WidgetPrefs.label("Отключить заставку при бездействии", "Disable the idle screensaver")
                            checked: WidgetPrefs.preventIdle
                            onClicked: WidgetPrefs.save("preventIdle", checked)
                        }
                        Label {
                            Layout.fillWidth: true
                            wrapMode: Text.Wrap
                            color: win.muted
                            text: WidgetPrefs.label("Экран останется включённым. Блокировка вручную и перед сном сохранится.",
                                "The screen stays awake. Manual locking and locking before sleep still work.")
                        }

                        Loader {
                            Layout.fillWidth: true
                            visible: active
                            active: win.page === 3 && !WidgetPrefs.preventIdle
                            sourceComponent: ColumnLayout {
                                spacing: 8
                                Section { text: WidgetPrefs.label("Пауза заставки", "Pause screensaver") }
                                Flow {
                                    Layout.fillWidth: true
                                    spacing: 6
                                    Action { text: WidgetPrefs.label("15 минут","15 minutes"); onClicked: win.sendTool("pause:15",false) }
                                    Action { text: WidgetPrefs.label("1 час","1 hour"); onClicked: win.sendTool("pause:60",false) }
                                    Action {
                                        text: WidgetPrefs.label("До конца воспроизведения","Until playback ends")
                                        onClicked: win.sendTool("pause:media" + (sources.visible && sources.currentValue ? ":" + sources.currentValue : ""),false)
                                    }
                                    Action { text: WidgetPrefs.label("Снять паузу","Resume"); onClicked: win.sendTool("pause:stop",false) }
                                }
                                Choice {
                                    id: sources
                                    Layout.fillWidth: true
                                    visible: !WidgetPrefs.presenting && count > 1
                                    Accessible.name: WidgetPrefs.label("Источник воспроизведения","Media player")
                                    model: WidgetPrefs.presenting ? [] : Mpris.players.values.filter(p => p.isPlaying)
                                    textRole: "identity"
                                    valueRole: "dbusName"
                                }
                                RowLayout {
                                    Layout.fillWidth: true
                                    visible: !WidgetPrefs.presenting
                                    Choice {
                                        id: program
                                        Layout.fillWidth: true
                                        Accessible.name: WidgetPrefs.label("Открытая программа", "Open application")
                                        model: WidgetPrefs.presenting ? [] : Array.from(new Set(Wayland.ToplevelManager.toplevels.values
                                            .map(w => w.appId).filter(id => !!id))).sort()
                                        displayText: currentText || WidgetPrefs.label("Нет открытых приложений","No open applications")
                                    }
                                    Action {
                                        enabled: !!program.currentText
                                        text: WidgetPrefs.label("До закрытия программы","Until the app closes")
                                        onClicked: win.sendTool("pause:app:"+program.currentText,false)
                                    }
                                }
                                Hint {
                                    text: win.pauseLabel ? WidgetPrefs.label("Пауза · ", "Paused · ") + (WidgetPrefs.presenting ? "●" : win.pauseLabel)
                                        : WidgetPrefs.label("Заставка снова включится при паузе, смене записи или остановке плеера MPRIS.",
                                            "The MPRIS pause ends when playback pauses, stops or the track changes.")
                                }
                            }
                        }
                        RowLayout {
                            objectName: "jump-forecast"
                            Layout.fillWidth: true
                            Label { Layout.fillWidth: true; text: WidgetPrefs.label("Прогноз заряда к", "Battery forecast at") }
                            AsciiField {
                                id: forecastTime
                                objectName: "forecastTime"
                                text: WidgetPrefs.batteryTarget
                                placeholderText: "18:00"
                                implicitWidth: 90
                                maximumLength: 5
                                validator: RegularExpressionValidator { regularExpression: /(?:[01]\d|2[0-3]):[0-5]\d/ }
                                onAccepted: if (acceptableInput) WidgetPrefs.save("batteryTarget",text)
                            }
                            Action {
                                text: WidgetPrefs.label("Сохранить","Save")
                                enabled: forecastTime.acceptableInput && forecastTime.text !== WidgetPrefs.batteryTarget
                                onClicked: WidgetPrefs.save("batteryTarget",forecastTime.text)
                            }
                        }
                        Hint {
                            text: WidgetPrefs.label("Укажи время в формате ЧЧ:ММ. Открой батарею в баре во время разрядки. При известном расходе увидишь прогноз для текущей нагрузки. Прошедшее время означает завтра.",
                                "Use HH:MM. Open the battery panel while discharging to see the estimate at the current load when power data is available. Past times mean tomorrow.")
                        }
                        RowLayout {
                            Layout.fillWidth: true
                            SettingCheck {
                                objectName: "batteryHistory"
                                text: WidgetPrefs.label("Заряд и расход по режимам за сутки", "24-hour charge and draw by mode")
                                checked: WidgetPrefs.batteryHistory
                                onClicked: WidgetPrefs.save("batteryHistory", checked)
                            }
                            ClearLog { journal: "battery" }
                        }
                        RowLayout {
                            Layout.fillWidth: true
                            SettingCheck {
                                text: WidgetPrefs.label("История износа за год", "One year of battery health")
                                checked: WidgetPrefs.healthHistory
                                onClicked: WidgetPrefs.save("healthHistory",checked)
                            }
                            ClearLog { journal: "wear" }
                        }
                        Hint {
                            text: WidgetPrefs.label("Графики открываются нажатием на батарею в баре. Заряд и мощность сохраняются раз в пять минут, ёмкость и циклы — раз в день.",
                                "Click the battery in the bar to see charts. Charge and draw are logged every five minutes, capacity and cycles once per day.")
                        }
                        Hint { visible: !!text; color: win.accent; text: win.toolMessage }
                        Rectangle { Layout.fillWidth: true; implicitHeight: 1; color: win.line }
                        Section { objectName: "jump-refresh"; text: WidgetPrefs.label("Частота встроенного экрана","Internal display refresh rate") }
                        Hint {
                            visible: WidgetPrefs.maximumSaving
                            text: WidgetPrefs.label("Максимальная экономия временно снижает частоту до ближайшей к 60 Гц. Выбранные ниже частоты сохраняются.",
                                "Maximum saving temporarily lowers the rate to the closest mode to 60 Hz. Your choices below are kept.")
                        }
                        RowLayout {
                            Layout.fillWidth: true
                            SettingCheck {
                                objectName: "autoRefresh"
                                enabled: !!WidgetPrefs.refreshPlan || rates.supported
                                checked: !!WidgetPrefs.refreshPlan
                                text: WidgetPrefs.label("Переключать при смене питания","Switch when power changes")
                                onClicked: { if (checked) rates.save(); else WidgetPrefs.save("refreshPlan",null) }
                            }
                            Item { Layout.fillWidth: true }
                            Action {
                                text: WidgetPrefs.label("Проверить","Detect")
                                enabled: !rates.running
                                onClicked: rates.running = true
                            }
                        }
                        Process {
                            id: rates
                            running: win.page === 3
                            command: ["python3","-I",Quickshell.shellPath("../base/scripts/display-rate.py"),"probe"]
                            property var panel: null
                            property string error: ""
                            readonly property bool supported: (panel?.rates.length || 0)>1
                            readonly property var list: (panel?.rates || []).map(rate =>
                                String(Math.round(rate/10)/100)+WidgetPrefs.label(" Гц"," Hz"))
                            function save() {
                                if (!supported || fromBattery.currentIndex<0 || fromAC.currentIndex<0) return
                                WidgetPrefs.save("refreshPlan",{name:panel.name,width:panel.width,height:panel.height,
                                    battery:panel.rates[fromBattery.currentIndex],ac:panel.rates[fromAC.currentIndex]})
                            }
                            stdout: StdioCollector {
                                onStreamFinished: {
                                    let data = {error:"failed"}
                                    try { data = JSON.parse(text) } catch (e) {}
                                    rates.error = data.error || ""
                                    rates.panel = data.panels?.[0] || null
                                    if (!rates.supported) return
                                    const options = rates.panel.rates
                                    const plan = WidgetPrefs.refreshPlan
                                    const low = options.reduce((a,b) => Math.abs(b-60000)<Math.abs(a-60000)?b:a)
                                    fromBattery.currentIndex = options.indexOf(options.includes(plan?.battery) ? plan.battery : low)
                                    fromAC.currentIndex = options.indexOf(options.includes(plan?.ac) ? plan.ac : options[options.length-1])
                                }
                            }
                        }
                        Flow {
                            Layout.fillWidth: true
                            visible: rates.supported
                            spacing: 8
                            Label { height: 32; text: WidgetPrefs.label("От батареи","Battery") }
                            Choice {
                                id: fromBattery
                                implicitWidth: 130
                                Accessible.name: WidgetPrefs.label("Частота от батареи","On battery")
                                model: rates.list
                                onActivated: if (WidgetPrefs.refreshPlan) rates.save()
                            }
                            Label { height: 32; text: WidgetPrefs.label("От сети","Plugged in") }
                            Choice {
                                id: fromAC
                                implicitWidth: 130
                                Accessible.name: WidgetPrefs.label("Частота от сети","Plugged in")
                                model: rates.list
                                onActivated: if (WidgetPrefs.refreshPlan) rates.save()
                            }
                        }
                        Hint {
                            text: rates.running ? WidgetPrefs.label("Проверяю режимы…","Reading display modes…")
                                : rates.error==="missing" ? WidgetPrefs.label("Установи пакет wlr-randr.","Install wlr-randr.")
                                : rates.error ? WidgetPrefs.label("Не удалось получить режимы экрана.","Could not read display modes.")
                                : !rates.supported ? WidgetPrefs.label("Для текущего разрешения нужны две поддерживаемые частоты.","Two supported rates at the current resolution are required.")
                                : rates.panel.name+"   "+rates.panel.width+" × "+rates.panel.height+"   ·   "
                                  + WidgetPrefs.label("Внешние мониторы сохраняют свои режимы.","External displays keep their modes.")
                        }
                        Rectangle { Layout.fillWidth: true; implicitHeight: 1; color: win.line }
                        Section { objectName: "jump-performance"; text: WidgetPrefs.label("Производительность","Performance") }
                        Repeater {
                            model: [
                                ["maximum",WidgetPrefs.label("Включает тихий профиль и экономию ЦП, отключает Boost, виджеты и подсветку клавиатуры. Яркость до 30%, частота около 60 Гц. Может потребоваться пароль.",
                                    "Uses quiet firmware and a power-efficient CPU profile. Turns off Boost, widgets and keyboard lights. Targets 30% brightness or less and 60 Hz. May require a password.")],
                                ["ultra",WidgetPrefs.label("Отключает CPU Boost, виджеты и эффекты OpenRGB. Метрики раз в минуту, в открытой панели раз в 5 с.",
                                    "Disables CPU Boost, widgets and OpenRGB effects. Metrics update every minute, or every 5 seconds in an open panel.")],
                                ["eco",WidgetPrefs.label("Метрики раз в 30 с, в открытой панели раз в 3 с. Спектр отключён, заставка блокировки статична.",
                                    "Metrics update every 30 seconds, or every 3 seconds in an open panel. Spectrum is off and the lock screen is static.")],
                                ["balanced",WidgetPrefs.label("Метрики раз в 8 с на рабочем столе и раз в секунду в панели. Спектр и анимации включены.",
                                    "Metrics update every 8 seconds on the desktop and every second in an open panel. Spectrum and animations are enabled.")],
                                ["performance",WidgetPrefs.label("Графики обновляются раз в 2 с на рабочем столе и раз в секунду в панели.",
                                    "Charts update every 2 seconds on the desktop and every second in an open panel.")]
                            ]
                            RowLayout {
                                id: powerRow
                                required property var modelData
                                Layout.fillWidth: true
                                Action {
                                    objectName: "power-" + powerRow.modelData[0]
                                    Layout.preferredWidth: 204
                                    text: WidgetPrefs.powerNames[powerRow.modelData[0]]
                                    marked: WidgetPrefs.powerMode === powerRow.modelData[0]
                                    enabled: !win.powerBusy
                                    onClicked: win.selectPower(powerRow.modelData[0])
                                }
                                Label { Layout.fillWidth: true; wrapMode: Text.Wrap; text: powerRow.modelData[1]; color: win.muted }
                            }
                        }
                        Rectangle { Layout.fillWidth: true; implicitHeight: 1; color: win.line }
                        Hint {
                            visible: WidgetPrefs.maximumSaving
                            text: WidgetPrefs.label("На паузе смена обоев, проверка пакетов, наблюдение за памятью и приложениями. Выбери другой режим для возврата настроек.",
                                "Wallpaper rotation, package checks, memory and app tracking are paused. Choose another mode to restore settings.")
                        }
                        Hint {
                            objectName: "powerResult"
                            visible: !!text
                            color: win.accent
                            text: powerWriter.running ? WidgetPrefs.label("Применяю настройки ноутбука…","Applying laptop settings…") : win.powerError
                        }
                        Action {
                            objectName: "retryPower"
                            visible: !win.powerBusy && (win.needsTuning || win.needsRestore)
                            text: win.needsRestore ? WidgetPrefs.label("Вернуть настройки ноутбука","Restore laptop settings")
                                : WidgetPrefs.label("Применить экономию к ноутбуку","Apply saving to laptop")
                            onClicked: win.selectPower(WidgetPrefs.powerMode)
                        }
                        Hint {
                            objectName: "powerEpp"
                            visible: WidgetPrefs.maximumSaving && win.firmware.eppTotal > 0
                            text: WidgetPrefs.label("Экономный режим ЦП (EPP)  ·  ","CPU power preference (EPP)  ·  ")
                                + (win.firmware.eppSaving || 0) + " / " + (win.firmware.eppTotal || 0)
                        }
                        Label {
                            Layout.fillWidth: true; wrapMode: Text.Wrap
                            visible: WidgetPrefs.ultraSaving || !!win.firmware.boostManaged
                            text: win.firmware.boostEnabled === false ? WidgetPrefs.label("CPU Boost отключён.", "CPU Boost is off.")
                                : win.firmware.boostEnabled === true ? WidgetPrefs.label("CPU Boost включён.", "CPU Boost is on.")
                                : WidgetPrefs.label("Драйвер не предоставляет общий переключатель CPU Boost.", "The driver has no global CPU Boost switch.")
                        }
                        Label {
                            Layout.fillWidth: true; wrapMode: Text.Wrap
                            text: win.firmware.active ? WidgetPrefs.label("Текущий профиль ноутбука: ", "Current laptop profile: ") + win.profileName(win.firmware.active)
                                                      : WidgetPrefs.label("Профили прошивки ACPI недоступны. Режим оболочки действует самостоятельно.", "ACPI firmware profiles unavailable. The shell profile is still active.")
                        }
                        Label {
                            Layout.fillWidth: true; wrapMode: Text.Wrap; color: win.muted
                            visible: !!win.firmware.active && !WidgetPrefs.maximumSaving
                            text: win.firmwareTarget ? WidgetPrefs.label("Для смены профиля прошивки может потребоваться пароль администратора.", "Changing the firmware profile may require an administrator password.")
                                                     : WidgetPrefs.label("Прошивка не предлагает профиль для выбранного режима.", "The firmware has no matching profile.")
                        }
                        Action {
                            visible: !!win.firmwareTarget && !WidgetPrefs.maximumSaving && !win.needsRestore
                            text: switchPower.running ? WidgetPrefs.label("Применяется…", "Applying…") : WidgetPrefs.label("Применить к ноутбуку · ", "Apply to laptop · ") + win.profileName(win.firmwareTarget)
                            enabled: !win.powerBusy && win.firmware.active !== win.firmwareTarget
                            onClicked: { win.powerError = ""; switchPower.running = true }
                        }
                        Section { objectName: "jump-charge"; text: WidgetPrefs.label("Предел заряда", "Charge limit") }
                        Label {
                            visible: !probe.running && !(win.firmware.batteries || []).length
                            text: WidgetPrefs.label("Драйвер батареи не предоставляет настройку предела заряда.", "The battery driver has no charge limit control.")
                            Layout.fillWidth: true
                            wrapMode: Text.Wrap
                        }
                        Repeater {
                            model: win.firmware.batteries || []
                            ColumnLayout {
                                id: batteryRow
                                required property var modelData
                                Label { text: batteryRow.modelData.name + WidgetPrefs.label(" · текущий предел ", " · current limit ") + batteryRow.modelData.limit + "%" }
                                RowLayout {
                                    Repeater {
                                        model: [60, 80, 100]
                                        Action {
                                            required property int modelData
                                            text: modelData + "%"
                                            marked: batteryRow.modelData.limit === modelData
                                            enabled: !marked && !win.powerBusy
                                            onClicked: {
                                                win.powerError = ""
                                                chargeWriter.exec([Quickshell.env("KIROSHI_CONTROL_BIN"), "charge-set",
                                                                   batteryRow.modelData.name, String(modelData)])
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }
                    PageSlot { number: 4; sourceComponent: DiagnosticsPage {} }
                    component DiagnosticsPage: SettingsPage {
                        spacing: 10
                        Section { objectName: "jump-stalls"; text: WidgetPrefs.label("Задержки оболочки","Shell stalls") }
                        Flow {
                            Layout.fillWidth: true
                            spacing: 8
                            SettingCheck {
                                objectName: "stallLogging"
                                text: WidgetPrefs.label("Записывать задержки", "Log stalls")
                                checked: WidgetPrefs.stallLogging
                                onClicked: WidgetPrefs.save("stallLogging",checked)
                            }
                            Choice {
                                Accessible.name: WidgetPrefs.label("Порог задержки","Delay threshold")
                                model: [40,80,160].map(n => WidgetPrefs.label("от ","from ")+n+WidgetPrefs.label(" мс"," ms"))
                                currentIndex: [40,80,160].indexOf(WidgetPrefs.stallThreshold)
                                onActivated: i => WidgetPrefs.save("stallThreshold",[40,80,160][i])
                            }
                            ClearLog { journal: "stalls" }
                        }
                        Hint {
                            text: WidgetPrefs.label("Журнал показывает задержку интерфейса, нагрузку и ближайшее действие. Совпадение по времени не доказывает причину. До 48 записей за сутки. В простое, при блокировке, демонстрации и экономии запись приостановлена.",
                                "UI delay, CPU and RAM usage and the nearest action. Timing alone cannot prove the cause. Up to 48 entries per day. Pauses when idle, locked, presenting or saving power.")
                        }
                        Hint { visible: !!text; color: win.accent; text: win.toolMessage }
                        Loader {
                            active: win.page === 4
                            visible: active
                            Layout.fillWidth: true
                            sourceComponent: Revelation.StallList { theme: win }
                        }
                        Rectangle { Layout.fillWidth: true; implicitHeight: 1; color: win.line }
                        Section { text: WidgetPrefs.label("Проверка компонентов","Component checks") }
                        RowLayout {
                            Action {
                                text: diagnostics.running ? WidgetPrefs.label("Проверяется…", "Checking…") : WidgetPrefs.label("Проверить", "Check")
                                enabled: !diagnostics.running
                                marked: true
                                onClicked: { win.diagnosticReport = ""; diagnostics.running = true }
                            }
                            Action {
                                text: WidgetPrefs.label("Скопировать отчёт", "Copy report")
                                enabled: !!win.diagnosticReport && !diagnostics.running
                                onClicked: Quickshell.clipboardText = win.diagnosticReport
                            }
                        }
                        Label {
                            Layout.fillWidth: true
                            text: win.diagnosticReport
                            wrapMode: Text.WrapAnywhere
                            font.family: win.mono
                        }
                    }
                    Label { visible: !!text; text: WidgetPrefs.message; color: win.accent }
                }
            }
        }
    }
}
