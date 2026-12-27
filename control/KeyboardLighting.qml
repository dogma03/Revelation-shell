pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls.Basic as C
import QtQuick.Layouts
import Quickshell

ColumnLayout {
    id: page
    objectName: "jump-openrgb"
    required property var theme
    readonly property var outputs: Quickshell.screens.map(s => s.name).filter(name => !!name)
    readonly property var choices: {
        const names = outputs.slice()
        if (WidgetPrefs.lightOutput && !names.includes(WidgetPrefs.lightOutput)) names.push(WidgetPrefs.lightOutput)
        return [""].concat(names)
    }
    readonly property bool active: WidgetPrefs.keyboardLight
    readonly property bool privateMode: WidgetPrefs.presenting || WidgetPrefs.ultraSaving
    readonly property var status: active && !privateMode && !probe.offline ? probe.data : null
    readonly property string hex: status?.state === "sync" && /^#[a-f0-9]{6}$/i.test(status.color) ? status.color : ""
    spacing: 8

    component Label: PageLabel { theme: page.theme }
    component Hint: Label { Layout.fillWidth: true; wrapMode: Text.Wrap; color: page.theme.muted }
    component Choice: PageChoice {
        required property int savedIndex
        theme: page.theme
        Layout.fillWidth: true
        Layout.minimumWidth: 95
        // Re-evaluate after a translated model or the monitor list is replaced.
        currentIndex: model?.length ? savedIndex : -1
    }

    ShellQuery {
        id: probe
        active: page.visible && page.theme.visible && !page.theme.minimized && page.active && !page.privateMode
        method: "keyboardLight"
        argument: "status"
        interval: 2200
    }
    RowLayout {
        Layout.fillWidth: true
        Label {
            Layout.fillWidth: true
            font.bold: true
            font.pixelSize: 16
            color: page.theme.accent
            wrapMode: Text.Wrap
            text: WidgetPrefs.label("Подсветка клавиатуры · OpenRGB","Keyboard lighting · OpenRGB")
        }
        OptionCheck {
            objectName: "keyboardLightToggle"
            theme: page.theme
            Layout.fillWidth: false
            checked: page.active
            text: WidgetPrefs.label("Цвет экрана","Screen sync")
            onClicked: WidgetPrefs.save("keyboardLight",checked)
        }
    }
    Hint {
        text: WidgetPrefs.label("ASUS TUF · Подсветка плавно повторяет цвета экрана. Уменьшенные кадры обрабатываются локально в памяти. При блокировке и в режиме демонстрации захват останавливается.",
                                "ASUS TUF · The keyboard follows the colors on screen. Small frames are processed locally in memory. Capture pauses on lock and in presentation mode.")
    }
    GridLayout {
        Layout.fillWidth: true
        columns: page.width < 495 ? 1 : 2
        columnSpacing: 22
        rowSpacing: 6
        Label { text: WidgetPrefs.label("Монитор","Display") }
        Choice {
            objectName: "keyboardLightScreen"
            Accessible.name: WidgetPrefs.label("Монитор для подсветки","Display for keyboard lighting")
            model: page.choices.map(name => name ? name+(page.outputs.includes(name) ? "" : WidgetPrefs.label(" · отключён"," · disconnected"))
                                                 : WidgetPrefs.label("За активным окном","Follow focused window"))
            savedIndex: Math.max(0,page.choices.indexOf(WidgetPrefs.lightOutput))
            onActivated: index => WidgetPrefs.save("lightOutput",page.choices[index])
        }
        Label { text: WidgetPrefs.label("Выбор цвета","Color source") }
        Choice {
            objectName: "keyboardLightStyle"
            Accessible.name: WidgetPrefs.label("Выбор цвета","Color source")
            model: [WidgetPrefs.label("Основной оттенок","Dominant hue"),WidgetPrefs.label("Средний цвет","Average color")]
            savedIndex: WidgetPrefs.lightStyle === "average" ? 1 : 0
            onActivated: index => WidgetPrefs.save("lightStyle",index ? "average" : "dominant")
        }
        Label { text: WidgetPrefs.label("Скорость перехода","Transition speed") }
        Choice {
            objectName: "keyboardLightTempo"
            Accessible.name: WidgetPrefs.label("Скорость перехода","Transition speed")
            model: [WidgetPrefs.label("Плавно","Soft"),WidgetPrefs.label("Обычно","Normal"),WidgetPrefs.label("Быстро","Fast")]
            savedIndex: ["soft","normal","fast"].indexOf(WidgetPrefs.lightTempo)
            onActivated: index => WidgetPrefs.save("lightTempo",["soft","normal","fast"][index])
        }
        Label { text: WidgetPrefs.label("Яркость эффекта","Effect brightness") }
        RowLayout {
            Layout.fillWidth: true
            C.Slider {
                id: intensity
                objectName: "keyboardLightBrightness"
                Accessible.name: WidgetPrefs.label("Яркость подсветки","Keyboard light brightness")
                Layout.fillWidth: true
                from: 10; to: 100; stepSize: 5
                snapMode: C.Slider.SnapAlways
                value: WidgetPrefs.lightBrightness
                property bool edited: false
                function save() {
                    if (!edited || pressed) return
                    edited = false
                    WidgetPrefs.save("lightBrightness",Math.round(value))
                }
                onMoved: { edited = true; save() }
                onPressedChanged: if (!pressed) save()
                padding: 2
                implicitHeight: 26
                background: Rectangle {
                    x: intensity.leftPadding
                    y: Math.round((intensity.height-height)/2)
                    width: intensity.availableWidth; height: 4
                    color: page.theme.line
                    Rectangle { width: parent.width*intensity.visualPosition; height: parent.height; color: page.theme.accent }
                }
                handle: Rectangle {
                    x: intensity.leftPadding + intensity.visualPosition*(intensity.availableWidth-width)
                    y: Math.round((intensity.height-height)/2)
                    width: 12; height: 18
                    color: intensity.pressed || intensity.visualFocus ? page.theme.ink : page.theme.accent
                }
            }
            Label {
                Layout.preferredWidth: 52
                horizontalAlignment: Text.AlignRight
                color: page.theme.accent
                text: Math.round(intensity.value)+"%"
            }
        }
    }
    OptionCheck {
        objectName: "keyboardLightBrighten"
        theme: page.theme
        checked: WidgetPrefs.lightBrighten
        text: WidgetPrefs.label("Выбирать более светлые оттенки","Prefer lighter shades")
        onClicked: WidgetPrefs.save("lightBrighten",checked)
    }
    OptionCheck {
        objectName: "keyboardLightServer"
        theme: page.theme
        checked: WidgetPrefs.lightServer
        text: WidgetPrefs.label("Запускать локальный сервер OpenRGB при необходимости","Start a local OpenRGB server when needed")
        onClicked: WidgetPrefs.save("lightServer",checked)
    }
    Rectangle {
        Layout.fillWidth: true
        implicitHeight: Math.max(48,info.implicitHeight+16)
        color: page.theme.surface
        border.color: page.theme.line
        RowLayout {
            id: info
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            anchors.margins: 10
            spacing: 10
            Rectangle {
                width: 30; height: 30
                visible: !!page.hex
                color: page.hex || page.theme.color
                border.color: page.theme.line
            }
            Label {
                objectName: "keyboardLightStatus"
                Layout.fillWidth: true
                wrapMode: Text.Wrap
                text: page.message()
            }
            PageAction {
                objectName: "retryKeyboardLight"
                visible: page.active && !page.privateMode && page.status?.state !== "sync"
                enabled: !probe.busy
                theme: page.theme
                text: WidgetPrefs.label("Повторить","Retry")
                onClicked: probe.send("retry")
            }
        }
    }
    function message() {
        if (!active) return WidgetPrefs.label("Выключено · захват экрана не выполняется","Off · no screen capture")
        if (WidgetPrefs.ultraSaving) return WidgetPrefs.label("Пауза · сильное энергосбережение","Paused · ultra power saving")
        if (WidgetPrefs.presenting || status?.state === "private") return WidgetPrefs.label("Пауза · приватность","Paused · privacy")
        if (probe.offline) return WidgetPrefs.label("Запусти обновлённую оболочку Revelation.","Start the updated Revelation shell.")
        switch (status?.state) {
        case "sync":
            return status.device+"  ·  "+status.output+"  "+hex.toUpperCase()
                +(WidgetPrefs.savingPower ? WidgetPrefs.label("  ·  экономия","  ·  power saving") : "")
        case "gui": case "server":
            return WidgetPrefs.label("В OpenRGB открой «SDK Server» и запусти сервер на 127.0.0.1:6742.",
                                     "In OpenRGB, open SDK Server and start the server at 127.0.0.1:6742.")
        case "install": return WidgetPrefs.label("Установи пакет openrgb и нажми «Повторить».","Install openrgb and click Retry.")
        case "grim": return WidgetPrefs.label("Для чтения экрана установи пакет grim.","Install grim to sample the screen.")
        case "mode": return WidgetPrefs.label("Для клавиатуры недоступен режим Direct.","Direct mode is unavailable on this keyboard.")
        case "keyboard":
            return WidgetPrefs.label("OpenRGB не видит клавиатуру ASUS TUF. Проверь список устройств в OpenRGB.",
                                     "ASUS TUF keyboard not found. Check the OpenRGB device list.")
        case "display": return WidgetPrefs.label("Пауза · выбранный монитор отключён","Paused · selected display disconnected")
        case "capture": return WidgetPrefs.label("Не удалось получить кадр. Проверь выбранный монитор и grim.",
                                                  "Could not capture a frame. Check the selected display and grim.")
        case "protocol": return WidgetPrefs.label("Не удалось прочитать данные OpenRGB SDK.","Could not read OpenRGB SDK data.")
        case "error": return WidgetPrefs.label("Не удалось запустить подсветку.","Could not start keyboard lighting.")
        case "detecting": return WidgetPrefs.label("Обновляю список устройств…","Refreshing devices…")
        default: return WidgetPrefs.label("Подключаюсь к OpenRGB…","Connecting to OpenRGB…")
        }
    }
}
