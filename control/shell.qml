pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Dialogs as Dialogs
import QtQuick.Layouts
import QtQuick.Controls.Basic as C
import Quickshell
import Quickshell.Io
import "." as Kiroshi

ShellRoot {
    id: root
    property bool outputRequested: true

    IpcHandler {
        target: "kiroshi-control"
        function show() {
            root.outputRequested = false
            Qt.callLater(() => root.outputRequested = true)
            win.visible = true
            win.minimized = false
            win.contentItem.Window.window?.requestActivate()
        }
    }

    Kiroshi.ActiveOutput {
        id: controlOutput
        requested: root.outputRequested
    }

    FloatingWindow {
        id: win
        onClosed: Qt.quit()
        title: WidgetPrefs.label("Управление Kiroshi", "Kiroshi Control")
        implicitWidth: 840
        implicitHeight: 720
        screen: controlOutput.target
        Kiroshi.ControlPalette { id: theme }
        color: theme.background
        readonly property color accent: theme.accent
        readonly property color ink: theme.ink
        readonly property color muted: theme.muted
        readonly property color surface: theme.surface
        readonly property color line: theme.line
        readonly property color hoverColor: theme.hover
        readonly property string mono: WidgetPrefs.interfaceFont
        property int page: 0
        property string status: ""
        property string details: ""

        property var firmware: ({active:"", targets:{}})
        property string powerError: ""
        readonly property string firmwareTarget: firmware.targets[WidgetPrefs.powerMode] || ""
        onPageChanged: {
            if (page === 3) probe.running = true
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
            powerError = ""
            const limit = mode === "ultra" && firmware.boostEnabled === true
            if (limit || (mode !== "ultra" && firmware.boostManaged)) {
                boostWriter.mode = mode
                boostWriter.exec([Quickshell.env("KIROSHI_CONTROL_BIN"), "power-boost",
                                  limit ? "off" : "restore"])
            } else {
                WidgetPrefs.save("powerMode", mode)
            }
        }
        Process {
            id: boostWriter
            environment: ({KIROSHI_LANGUAGE: WidgetPrefs.language})
            property string mode: ""
            stderr: SplitParser { onRead: line => win.powerError = line }
            onExited: code => {
                if (code === 0) WidgetPrefs.save("powerMode", mode)
                else if (!win.powerError) win.powerError = WidgetPrefs.label("Не удалось изменить CPU Boost", "Could not change CPU Boost")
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
        component Action: C.Button {
            id: button
            property bool marked: checkable && checked
            leftPadding: 14; rightPadding: 14; topPadding: 8; bottomPadding: 8
            opacity: enabled ? 1 : 0.52
            contentItem: Label {
                text: button.text
                elide: Text.ElideRight
                color: button.marked ? win.color : win.ink
                horizontalAlignment: Text.AlignHCenter
                font.bold: button.marked
            }
            background: Rectangle {
                radius: 0
                color: button.marked ? win.accent : button.hovered ? win.hoverColor : win.surface
                border.color: button.visualFocus ? win.ink : button.marked ? win.accent : win.line
            }
        }
        component SettingCheck: C.CheckBox {
            id: check
            Layout.fillWidth: true
            padding: 6
            spacing: 8
            opacity: enabled ? 1 : 0.52
            indicator: Rectangle {
                implicitWidth: 16
                implicitHeight: 16
                x: check.leftPadding
                anchors.verticalCenter: parent.verticalCenter
                color: check.checked ? win.accent : win.surface
                border.color: check.visualFocus ? win.ink : check.hovered || check.checked ? win.accent : win.line
                Label {
                    anchors.centerIn: parent
                    visible: check.checked
                    text: "✓"
                    color: win.color
                }
            }
            contentItem: Label {
                leftPadding: check.indicator.width + check.spacing
                text: check.text
                wrapMode: Text.Wrap
            }
        }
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
        Process {
            id: installer
            environment: ({KIROSHI_LANGUAGE: WidgetPrefs.language})
            command: [Quickshell.env("KIROSHI_CONTROL_BIN"), "install"]
            stdout: SplitParser { onRead: line => win.details = (win.details+"\n"+line).slice(-4000) }
            stderr: SplitParser { onRead: line => win.details = (win.details+"\n"+line).slice(-4000) }
            onExited: code => win.status = code === 0 ? WidgetPrefs.label("Установка завершена", "Installation complete") : WidgetPrefs.label("Не удалось установить Kiroshi", "Could not install Kiroshi")
        }
        Process {
            id: launch
            command: ["qs", "-n", "-d", "-c", "kiroshi"]
            onExited: code => win.status = code === 0 ? WidgetPrefs.label("Kiroshi запущен", "Kiroshi is running") : WidgetPrefs.label("Ошибка запуска Kiroshi", "Could not start Kiroshi")
            stderr: SplitParser { onRead: line => win.details = (win.details+"\n"+line).slice(-4000) }
        }
        property var backupSections: ({})
        property var chosenSections: []
        property string backupUrl: ""
        property string backupMessage: ""
        readonly property var sectionNames: ({ascii:WidgetPrefs.label("Оформление ASCII", "ASCII effects"), widgets:WidgetPrefs.label("Расположение виджетов", "Widget positions"), appearance:WidgetPrefs.label("Оформление и анимации", "Appearance and animations"),
                                              power:WidgetPrefs.label("Режим питания Kiroshi", "Kiroshi power mode"), notifications:WidgetPrefs.label("Правила уведомлений", "Notification rules")})
        function runBackup(action, url) {
            backupMessage = ""
            backupJob.action = action
            backupJob.exec(["python3", Quickshell.shellPath("backup.py"), action, url].concat(
                action === "restore" ? chosenSections : []))
        }
        Dialogs.FileDialog {
            id: backupDialog
            nameFilters: [WidgetPrefs.label("Копии Kiroshi (*.json)", "Kiroshi backups (*.json)"), WidgetPrefs.label("Все файлы (*)", "All files (*)")]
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
                paletteMessage.text = ""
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
                text: WidgetPrefs.label("KIROSHI   /   УПРАВЛЕНИЕ", "KIROSHI   /   CONTROL")
                color: win.accent
                font.family: win.mono
                font.letterSpacing: 2
                font.bold: true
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
                spacing: 5
                Repeater {
                    model: [WidgetPrefs.label("Рабочий стол", "Desktop"),WidgetPrefs.label("Оформление", "Appearance"),WidgetPrefs.label("Оболочка", "Shell"),WidgetPrefs.label("Питание", "Power"),WidgetPrefs.label("Диагностика", "Diagnostics"),WidgetPrefs.label("Бар", "Bar"),"ASCII"]
                    Action {
                        required property string modelData
                        required property int index
                        text: modelData
                        leftPadding: 10; rightPadding: 10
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
                    width: scroll.availableWidth
                    spacing: 12
                    Section { text: [WidgetPrefs.label("Виджеты", "Widgets"),WidgetPrefs.label("Внешний вид", "Appearance"),WidgetPrefs.label("Управление оболочкой", "Shell controls"),WidgetPrefs.label("Питание и производительность", "Power and performance"),WidgetPrefs.label("Диагностика оболочки", "Shell diagnostics"),WidgetPrefs.label("Настройка бара", "Bar settings"),WidgetPrefs.label("Режим ASCII", "ASCII mode")][win.page] }
                    Loader {
                        active: win.page === 6
                        visible: active
                        Layout.fillWidth: true
                        sourceComponent: ColumnLayout {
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
                                        onExited: code => asciiMessage.text = code === 0 ? "" : WidgetPrefs.label("Запусти обновлённую оболочку Kiroshi.", "Start the updated Kiroshi shell.")
                                    }
                                }
                                Action {
                                    text: {
                                        switch (brightnessKeys.mode) {
                                        case "remove": return WidgetPrefs.label("Убрать клавиши яркости Kiroshi", "Remove Kiroshi brightness keys")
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
                                Kiroshi.AsciiCanvas {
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
                    ColumnLayout {
                        visible: win.page === 5
                        Layout.fillWidth: true
                        Kiroshi.BarPreview {
                            Layout.fillWidth: true
                            accent: win.accent
                            ink: win.ink
                            muted: win.muted
                            surface: win.surface
                            line: win.line
                            hoverColor: win.hoverColor
                            backgroundColor: win.color
                        }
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
                    RowLayout {
                        visible: win.page === 0 && !WidgetPrefs.asciiEnabled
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
                    Kiroshi.WidgetPreview {
                        visible: win.page === 0
                        Layout.fillWidth: true
                        theme: win
                        viewport: scroll.contentItem
                    }
                    RowLayout {
                        visible: win.page === 0
                        Action {
                            id: widgetList
                            objectName: "widgetList"
                            checkable: true
                            text: checked ? WidgetPrefs.label("Свернуть список", "Collapse list") : WidgetPrefs.label("Настроить списком", "Edit as list")
                        }
                        Action {
                            text: WidgetPrefs.label("Вернуть исходное расположение", "Restore default layout")
                            onClicked: WidgetPrefs.resetWidgets()
                        }
                    }
                    ColumnLayout {
                        visible: win.page === 0 && (WidgetPrefs.values.artWeather > 0 || !!WidgetPrefs.weatherCity)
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
                        model: win.page === 0 && widgetList.checked ? WidgetPrefs.catalog : []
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
                    ColumnLayout {
                        visible: win.page === 1
                        Layout.fillWidth: true
                        spacing: 12
                        RowLayout {
                            Label { Layout.fillWidth: true; text: WidgetPrefs.label("Режим оболочки", "Shell mode") }
                            Choice {
                                Accessible.name: WidgetPrefs.label("Режим оболочки", "Shell mode")
                                model: [WidgetPrefs.label("Обычный", "Full"), WidgetPrefs.label("Минимализм", "Minimal")]
                                currentIndex: WidgetPrefs.minimalBar ? 1 : 0
                                onActivated: index => WidgetPrefs.save("minimalBar", index === 1)
                            }
                        }
                        RowLayout {
                            Layout.fillWidth: true
                            Section { text: WidgetPrefs.label("Анимация панелей", "Panel animations"); Layout.fillWidth: true }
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
                            Kiroshi.PanelPreview {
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
                        RowLayout {
                            Layout.fillWidth: true
                            Label { text: WidgetPrefs.label("Шрифт интерфейса", "Interface font") }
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
                                            text: WidgetPrefs.label("Кироши · Aa 012345", "Kiroshi · Aa 012345")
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
                            Section { text: WidgetPrefs.label("Обои", "Wallpaper"); Layout.fillWidth: true }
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
                                sourceComponent: Kiroshi.WallpaperPreview {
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
                            checked: WidgetPrefs.rotateWallpaper
                            onClicked: WidgetPrefs.save("rotateWallpaper", checked)
                        }
                        Section { text: WidgetPrefs.label("Кастомные палитры", "Custom palettes") }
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
                    ColumnLayout {
                        visible: win.page===2
                        Layout.fillWidth: true
                        spacing: 12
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
                        Section { text: WidgetPrefs.label("Резервная копия", "Backup") }
                        RowLayout {
                            enabled: !backupJob.running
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
                            enabled: !backupJob.running && win.chosenSections.length > 0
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
                    ColumnLayout {
                        visible: win.page === 3
                        Layout.fillWidth: true
                        spacing: 12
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
                        Repeater {
                            model: [
                                ["ultra",WidgetPrefs.label("Макс. экономия", "Ultra saving"),WidgetPrefs.label("Отключает CPU Boost при поддержке драйвером и убирает виджеты рабочего стола. Метрики раз в минуту, в открытой панели — раз в 5 с.", "Disables CPU Boost on supported drivers and hides desktop widgets. Metrics update every minute, or every 5 seconds in an open panel.")],
                                ["eco",WidgetPrefs.label("Экономия", "Power saving"),WidgetPrefs.label("Метрики раз в 30 с, в открытой панели — раз в 3 с. Музыкальный спектр отключён, заставка блокировки статична.", "Metrics update every 30 seconds, or every 3 seconds in an open panel. The music spectrum is off and the lock screen is static.")],
                                ["balanced",WidgetPrefs.label("Баланс", "Balanced"),WidgetPrefs.label("Обычный ритм оболочки: по умолчанию 8 с на рабочем столе и 1 с в открытой панели. Спектр и анимации включены.", "Metrics update every 8 seconds on the desktop and every second in an open panel. Spectrum and animations are enabled.")],
                                ["performance",WidgetPrefs.label("Производительность", "Performance"),WidgetPrefs.label("Более частое обновление графиков: раз в 2 с на рабочем столе и раз в 1 с в панели.", "Charts update every 2 seconds on the desktop and every second in an open panel.")]
                            ]
                            RowLayout {
                                id: powerRow
                                required property var modelData
                                Layout.fillWidth: true
                                Action {
                                    Layout.preferredWidth: 162
                                    text: powerRow.modelData[1]
                                    marked: WidgetPrefs.powerMode === powerRow.modelData[0]
                                    enabled: !switchPower.running && !boostWriter.running && !probe.running
                                    onClicked: win.selectPower(powerRow.modelData[0])
                                }
                                Label { Layout.fillWidth: true; wrapMode: Text.Wrap; text: powerRow.modelData[2]; color: win.muted }
                            }
                        }
                        Rectangle { Layout.fillWidth: true; implicitHeight: 1; color: win.line }
                        Label {
                            Layout.fillWidth: true; wrapMode: Text.Wrap
                            visible: WidgetPrefs.ultraSaving || !!win.firmware.boostManaged
                            text: win.firmware.boostEnabled === false ? WidgetPrefs.label("CPU Boost отключён.", "CPU Boost is off.")
                                : win.firmware.boostEnabled === true ? WidgetPrefs.label("CPU Boost включён. Выбери «Макс. экономия», чтобы отключить его.", "CPU Boost is on. Select Ultra saving to disable it.")
                                : WidgetPrefs.label("Драйвер не предоставляет общий переключатель CPU Boost.", "The driver has no global CPU Boost switch.")
                        }
                        Label {
                            Layout.fillWidth: true; wrapMode: Text.Wrap
                            text: win.firmware.active ? WidgetPrefs.label("Текущий профиль ноутбука: ", "Current laptop profile: ") + win.profileName(win.firmware.active)
                                                      : WidgetPrefs.label("Профили прошивки ACPI недоступны. Режим оболочки действует самостоятельно.", "ACPI firmware profiles unavailable. The shell profile is still active.")
                        }
                        Label {
                            Layout.fillWidth: true; wrapMode: Text.Wrap; color: win.muted
                            visible: !!win.firmware.active
                            text: win.firmwareTarget ? WidgetPrefs.label("Для смены профиля прошивки может потребоваться пароль администратора.", "Changing the firmware profile may require an administrator password.")
                                                     : WidgetPrefs.label("Прошивка не предлагает профиль для выбранного режима.", "The firmware has no matching profile.")
                        }
                        Action {
                            visible: !!win.firmwareTarget
                            text: switchPower.running ? WidgetPrefs.label("Применяется…", "Applying…") : WidgetPrefs.label("Применить к ноутбуку · ", "Apply to laptop · ") + win.profileName(win.firmwareTarget)
                            enabled: !switchPower.running && !boostWriter.running && !probe.running && win.firmware.active !== win.firmwareTarget
                            onClicked: { win.powerError = ""; switchPower.running = true }
                        }
                        Section { text: WidgetPrefs.label("Предел заряда", "Charge limit") }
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
                                            enabled: !marked && !chargeWriter.running && !probe.running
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
                        Label { Layout.fillWidth: true; wrapMode: Text.Wrap; visible: !!text; text: win.powerError; color: win.accent }
                    }
                    ColumnLayout {
                        visible: win.page === 4
                        Layout.fillWidth: true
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
