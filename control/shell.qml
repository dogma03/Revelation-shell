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
        title: "Kiroshi Control"
        implicitWidth: 840
        implicitHeight: 720
        screen: controlOutput.target
        color: "#101615"
        readonly property color accent: WidgetPrefs.accent || "#78cbbb"
        readonly property color ink: "#e1e9e5"
        readonly property color muted: "#a0b2aa"
        readonly property color surface: "#19221f"
        property int page: 0
        property string status: ""
        property string details: ""

        property var firmware: ({active:"", targets:{}})
        property string powerError: ""
        readonly property string firmwareTarget: firmware.targets[WidgetPrefs.powerMode] || ""
        onPageChanged: if (page === 3) probe.running = true
        Process {
            id: probe
            command: [Quickshell.env("KIROSHI_CONTROL_BIN"), "power-status"]
            stdout: SplitParser {
                onRead: line => {
                    try { win.firmware = JSON.parse(line) }
                    catch(e) { win.powerError = "Не удалось прочитать состояние питания" }
                }
            }
        }
        Process {
            id: switchPower
            command: [Quickshell.env("KIROSHI_CONTROL_BIN"), "power-set", WidgetPrefs.powerMode]
            stderr: SplitParser { onRead: line => win.powerError = line }
            onExited: code => {
                if (code !== 0 && !win.powerError) win.powerError = "Системный режим не применён"
                probe.running = true
            }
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
            property string mode: ""
            stderr: SplitParser { onRead: line => win.powerError = line }
            onExited: code => {
                if (code === 0) WidgetPrefs.save("powerMode", mode)
                else if (!win.powerError) win.powerError = "Не удалось изменить CPU Boost"
                probe.running = true
            }
        }
        Process {
            id: chargeWriter
            stderr: SplitParser { onRead: line => win.powerError = line }
            onExited: code => {
                if (code !== 0 && !win.powerError) win.powerError = "Не удалось изменить предел заряда"
                probe.running = true
            }
        }
        component Label: Text {
            color: win.ink
            font.family: "Inter"
            font.pixelSize: 14
            textFormat: Text.PlainText
            verticalAlignment: Text.AlignVCenter
        }
        component Action: C.Button {
            id: button
            property bool marked: false
            leftPadding: 14; rightPadding: 14; topPadding: 8; bottomPadding: 8
            opacity: enabled ? 1 : 0.52
            contentItem: Label {
                text: button.text
                color: button.marked ? win.color : win.ink
                horizontalAlignment: Text.AlignHCenter
                font.bold: button.marked
            }
            background: Rectangle {
                radius: 5
                color: button.marked ? win.accent : button.hovered ? "#304039" : "#202c27"
                border.color: button.visualFocus ? "#ffffff" : button.marked ? win.accent : "#37473e"
            }
        }
        component Choice: C.ComboBox {
            id: choice
            implicitWidth: 160
            implicitHeight: 32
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
            background: Rectangle { radius: 4; color: "#202c27"; border.color: choice.activeFocus || choice.hovered ? win.accent : "#3a4942" }
        }
        component Section: Label { font.pixelSize: 22; font.bold: true }
        Process {
            id: installer
            command: [Quickshell.env("KIROSHI_CONTROL_BIN"), "install"]
            stdout: SplitParser { onRead: line => win.details = (win.details+"\n"+line).slice(-4000) }
            stderr: SplitParser { onRead: line => win.details = (win.details+"\n"+line).slice(-4000) }
            onExited: code => win.status = code === 0 ? "Установка завершена" : "Не удалось установить Kiroshi"
        }
        Process {
            id: launch
            command: ["qs", "-n", "-d", "-c", "kiroshi"]
            onExited: code => win.status = code === 0 ? "Kiroshi запущен" : "Ошибка запуска Kiroshi"
            stderr: SplitParser { onRead: line => win.details = (win.details+"\n"+line).slice(-4000) }
        }
        property var backupSections: ({})
        property var chosenSections: []
        property string backupUrl: ""
        property string backupMessage: ""
        readonly property var sectionNames: ({widgets:"Расположение виджетов", appearance:"Цвет и прозрачность",
                                              power:"Режим питания Kiroshi", notifications:"Правила уведомлений"})
        function runBackup(action, url) {
            backupMessage = ""
            backupJob.action = action
            backupJob.exec(["python3", Quickshell.shellPath("backup.py"), action, url].concat(
                action === "restore" ? chosenSections : []))
        }
        Dialogs.FileDialog {
            id: backupDialog
            nameFilters: ["Копии Kiroshi (*.json)", "Все файлы (*)"]
            defaultSuffix: "json"
            onAccepted: {
                win.backupSections = ({})
                win.backupUrl = selectedFile.toString()
                win.runBackup(fileMode === Dialogs.FileDialog.SaveFile ? "save" : "inspect", win.backupUrl)
            }
        }
        Process {
            id: backupJob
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
                    if (!win.backupMessage) win.backupMessage = "Не удалось выполнить операцию с копией"
                } else if (action !== "inspect") {
                    win.backupMessage = action === "save" ? "Копия сохранена" : "Выбранные разделы восстановлены"
                    win.backupSections = ({})
                }
            }
        }
        property string diagnosticReport: ""
        Process {
            id: diagnostics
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
                text: "KIROSHI   /   CONTROL"
                color: win.accent
                font.family: "IBM Plex Mono"
                font.letterSpacing: 2
                font.bold: true
            }
            RowLayout {
                spacing: 5
                Repeater {
                    model: ["Рабочий стол","Оформление","Оболочка","Питание","Диагностика"]
                    Action {
                        required property string modelData
                        required property int index
                        text: modelData
                        marked: win.page === index
                        onClicked: win.page = index
                    }
                }
            }
            Rectangle { Layout.fillWidth: true; implicitHeight: 1; color: "#34443b" }
            C.ScrollView {
                id: scroll
                Layout.fillHeight: true
                Layout.fillWidth: true
                contentWidth: availableWidth
                C.ScrollBar.horizontal.policy: C.ScrollBar.AlwaysOff
                ColumnLayout {
                    width: scroll.availableWidth
                    spacing: 12
                    Section { text: ["Виджеты","Цвет и прозрачность","Управление оболочкой","Питание и производительность","Диагностика оболочки"][win.page] }
                    GridLayout {
                        visible: win.page === 0
                        columns: 2
                        rowSpacing: 3; columnSpacing: 3
                        Layout.fillWidth: true
                        Repeater {
                            model: [1,2,3,4]
                            Rectangle {
                                id: quadrant
                                required property int modelData
                                readonly property var entries: WidgetPrefs.catalog.filter(item=>WidgetPrefs.position(item)===modelData)
                                Layout.fillWidth: true
                                implicitHeight: 56
                                radius: 4
                                color: win.surface
                                Column {
                                    anchors { left: parent.left; right: parent.right; verticalCenter: parent.verticalCenter; margins: 12 }
                                    spacing: 2
                                    Label { color: win.accent; font.pixelSize: 12; text: WidgetPrefs.positions[quadrant.modelData]+"   ·   "+quadrant.entries.length }
                                    Label { width: parent.width; elide: Text.ElideRight; text: quadrant.entries.map(item=>item[1]).join(" · ") || "Свободно"; font.pixelSize: 12 }
                                }
                            }
                        }
                    }
                    Repeater {
                        model: win.page===0 ? WidgetPrefs.catalog : []
                        RowLayout {
                            id: setting
                            required property var modelData
                            Layout.fillWidth: true
                            Label { Layout.fillWidth: true; text: setting.modelData[1] }
                            Choice {
                                model: WidgetPrefs.positions
                                currentIndex: WidgetPrefs.position(setting.modelData)
                                onActivated: i => WidgetPrefs.save(setting.modelData[0],i)
                            }
                        }
                    }
                    ColumnLayout {
                        visible: win.page === 1
                        Layout.fillWidth: true
                        spacing: 12
                        Label { text: "Акцент оболочки"; color: win.muted }
                        GridLayout {
                            columns: win.width < 520 ? 2 : 3
                            Repeater {
                                model: [["Из обоев",""],["Бирюза","#69c9b5"],["Латунь","#c69b62"],["Сталь","#879cb6"],["Аметист","#ac87bd"]]
                                Action {
                                    required property var modelData
                                    text: modelData[0]
                                    marked: WidgetPrefs.accent === modelData[1]
                                    leftPadding: 30
                                    Rectangle {
                                        x: 12; anchors.verticalCenter: parent.verticalCenter
                                        width: 9; height: 9; radius: 5
                                        color: parent.modelData[1] || "#c0ccc5"
                                        border.color: "#39423d"
                                    }
                                    onClicked: WidgetPrefs.save("accent",modelData[1])
                                }
                            }
                        }
                        RowLayout {
                            Label { text: "Непрозрачность фона"; Layout.fillWidth: true }
                            Choice {
                                model: ["60%","80%","100%"]
                                currentIndex: [0.6,0.8,1].indexOf(WidgetPrefs.opacity)
                                onActivated: i => WidgetPrefs.save("opacity",[0.6,0.8,1][i])
                            }
                        }
                        Rectangle {
                            Layout.fillWidth: true
                            implicitHeight: 92; radius: 5
                            color: Qt.rgba(0.18,0.25,0.23,WidgetPrefs.opacity)
                            Column {
                                anchors { left: parent.left; verticalCenter: parent.verticalCenter; leftMargin: 16 }
                                spacing: 5
                                Label { text: "Пример виджета"; font.pixelSize: 12; color: win.muted }
                                Label { text: "CPU   ▁▂▅▃▇▆▄▂▁▃▆▃"; font.family: "monospace"; font.pixelSize: 19; color: win.accent }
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
                            text: "Первая установка добавит оболочку в каталог Quickshell. В существующем профиле обновятся виджеты, настройки оформления и форма установленного локскрина."
                            color: win.muted
                        }
                        RowLayout {
                            Action {
                                text: installer.running ? "Устанавливается…" : "Установить / обновить"
                                marked: true
                                enabled: !installer.running && !launch.running
                                onClicked: { win.status=""; win.details=""; installer.running=true }
                            }
                            Action {
                                text: "Запустить"
                                enabled: !installer.running && !launch.running
                                onClicked: launch.running=true
                            }
                        }
                        Section { text: "Резервная копия" }
                        RowLayout {
                            enabled: !backupJob.running
                            Action {
                                text: "Сохранить настройки…"
                                onClicked: { backupDialog.fileMode = Dialogs.FileDialog.SaveFile; backupDialog.open() }
                            }
                            Action {
                                text: "Восстановить из файла…"
                                onClicked: { backupDialog.fileMode = Dialogs.FileDialog.OpenFile; backupDialog.open() }
                            }
                        }
                        Repeater {
                            model: Object.keys(win.backupSections)
                            Action {
                                required property string modelData
                                marked: win.chosenSections.includes(modelData)
                                text: (marked ? "☑ " : "☐ ") + win.sectionNames[modelData]
                                    + (win.backupSections[modelData] ? " · " + win.backupSections[modelData] : " · по умолчанию")
                                onClicked: win.chosenSections = marked ? win.chosenSections.filter(k => k !== modelData)
                                                                      : win.chosenSections.concat([modelData])
                            }
                        }
                        Action {
                            text: "Восстановить выбранное"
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
                            font.family: "monospace"
                            font.pixelSize: 11
                            color: win.muted
                        }
                    }
                    ColumnLayout {
                        visible: win.page === 3
                        Layout.fillWidth: true
                        spacing: 12
                        Repeater {
                            model: [
                                ["ultra","Макс. экономия","Отключает CPU Boost при поддержке драйвером и убирает виджеты рабочего стола. Метрики раз в минуту, в открытой панели — раз в 5 с."],
                                ["eco","Экономия","Метрики раз в 30 с, в открытой панели — раз в 3 с. Музыкальный спектр отключён, заставка блокировки статична."],
                                ["balanced","Баланс","Обычный ритм оболочки: по умолчанию 8 с на рабочем столе и 1 с в открытой панели. Спектр и анимации включены."],
                                ["performance","Производительность","Более частое обновление графиков: раз в 2 с на рабочем столе и раз в 1 с в панели."]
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
                        Rectangle { Layout.fillWidth: true; implicitHeight: 1; color: "#34443b" }
                        Label {
                            Layout.fillWidth: true; wrapMode: Text.Wrap
                            visible: WidgetPrefs.ultraSaving || !!win.firmware.boostManaged
                            text: win.firmware.boostEnabled === false ? "CPU Boost отключён."
                                : win.firmware.boostEnabled === true ? "CPU Boost включён. Выбери «Макс. экономия», чтобы отключить его."
                                : "Драйвер не предоставляет общий переключатель CPU Boost."
                        }
                        Label {
                            Layout.fillWidth: true; wrapMode: Text.Wrap
                            text: win.firmware.active ? "Текущий профиль ноутбука: " + win.firmware.active
                                                      : "Профили прошивки ACPI недоступны. Режим оболочки действует самостоятельно."
                        }
                        Label {
                            Layout.fillWidth: true; wrapMode: Text.Wrap; color: win.muted
                            visible: !!win.firmware.active
                            text: win.firmwareTarget ? "Для смены профиля прошивки может потребоваться пароль администратора."
                                                     : "Прошивка не предлагает профиль для выбранного режима."
                        }
                        Action {
                            visible: !!win.firmwareTarget
                            text: switchPower.running ? "Применяется…" : "Применить к ноутбуку · " + win.firmwareTarget
                            enabled: !switchPower.running && !boostWriter.running && !probe.running && win.firmware.active !== win.firmwareTarget
                            onClicked: { win.powerError = ""; switchPower.running = true }
                        }
                        Section { text: "Предел заряда" }
                        Label {
                            visible: !probe.running && !(win.firmware.batteries || []).length
                            text: "Драйвер батареи не предоставляет настройку предела заряда."
                            Layout.fillWidth: true
                            wrapMode: Text.Wrap
                        }
                        Repeater {
                            model: win.firmware.batteries || []
                            ColumnLayout {
                                id: batteryRow
                                required property var modelData
                                Label { text: batteryRow.modelData.name + " · текущий предел " + batteryRow.modelData.limit + "%" }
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
                                text: diagnostics.running ? "Проверяется…" : "Проверить"
                                enabled: !diagnostics.running
                                marked: true
                                onClicked: { win.diagnosticReport = ""; diagnostics.running = true }
                            }
                            Action {
                                text: "Скопировать отчёт"
                                enabled: !!win.diagnosticReport && !diagnostics.running
                                onClicked: Quickshell.clipboardText = win.diagnosticReport
                            }
                        }
                        Label {
                            Layout.fillWidth: true
                            text: win.diagnosticReport
                            wrapMode: Text.WrapAnywhere
                            font.family: "monospace"
                        }
                    }
                    Label { visible: !!text; text: WidgetPrefs.message; color: win.accent }
                }
            }
        }
    }
}
