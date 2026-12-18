import QtQuick
import QtQuick.Layouts
import QtQuick.Controls.Basic as Controls
import Quickshell
import Quickshell.Io

RowLayout {
    id: editor
    signal edited()
    required property string imagePath
    property string effect: Wallpaper.filterSettings[0]
    property int strength: Number(Wallpaper.filterSettings[1])
    readonly property var options: [
        ["none", WidgetPrefs.label("Без фильтра", "No filter")], ["dim", WidgetPrefs.label("Темнее", "Darker")], ["blur", WidgetPrefs.label("Размытие", "Blur")],
        ["cyan", WidgetPrefs.label("Бирюза", "Turquoise")], ["amber", WidgetPrefs.label("Янтарь", "Amber")], ["violet", WidgetPrefs.label("Фиолет", "Violet")],
        ["negative", WidgetPrefs.label("Негатив", "Negative")], ["mono", WidgetPrefs.label("Монохром", "Monochrome")], ["sepia", WidgetPrefs.label("Сепия", "Sepia")]
    ]
    readonly property string request: JSON.stringify([imagePath, effect, strength, WidgetPrefs.asciiWallpaper])
    readonly property bool original: !WidgetPrefs.asciiWallpaper && (effect === "none" || strength === 0)
    property string rendered: ""
    property string completed: ""
    property string failed: ""
    readonly property bool ready: original || completed === request
    onRequestChanged: debounce.restart()
    Timer {
        id: debounce
        interval: 140
        onTriggered: {
            if (editor.original || !editor.imagePath || worker.running || editor.ready) return
            worker.key = editor.request
            worker.exec(["bash", Quickshell.shellPath("scripts/wallpaper-render.sh"), "preview",
                         editor.imagePath, editor.effect, String(editor.strength), WidgetPrefs.asciiWallpaper ? "ascii" : "plain"])
        }
    }
    Process {
        id: worker
        property string key
        stdout: StdioCollector { id: output }
        onExited: code => {
            if (key !== editor.request) { debounce.restart(); return }
            if (code === 0 && output.text.startsWith("data:image/jpeg;base64,")) {
                editor.rendered = output.text
                editor.completed = key
                editor.failed = ""
            } else editor.failed = key
        }
    }
    Rectangle {
        Layout.preferredWidth: 155
        implicitHeight: 84
        color: Theme.bg
        Image {
            anchors.fill: parent
            anchors.margins: 1
            source: editor.original && editor.imagePath ? Wallpaper.fileUrl(editor.imagePath)
                  : editor.ready ? editor.rendered : ""
            asynchronous: true
            sourceSize.width: 310
            fillMode: Image.PreserveAspectFit
            cache: false
        }
        Text {
            anchors.centerIn: parent
            visible: !editor.ready && !!editor.imagePath
            text: editor.failed === editor.request ? WidgetPrefs.label("Ошибка фильтра", "Filter error") : WidgetPrefs.label("Обработка…", "Processing…")
            color: Theme.muted
            font.family: Theme.mono
        }
    }
    ColumnLayout {
        Layout.fillWidth: true
        Controls.Button {
            id: ascii
            text: "ASCII"
            checkable: true
            checked: WidgetPrefs.asciiWallpaper
            onClicked: WidgetPrefs.save("asciiWallpaper", checked)
            leftPadding: 9
            rightPadding: 9
            topPadding: 3
            bottomPadding: 3
            contentItem: Text {
                text: ascii.text
                color: ascii.checked ? Theme.bg : Theme.fg
                font.family: Theme.mono
                font.pixelSize: Theme.fontSize - 1
                horizontalAlignment: Text.AlignHCenter
            }
            background: Rectangle {
                color: ascii.checked ? Theme.accent : ascii.hovered ? Theme.line : Theme.bg
                border.color: ascii.visualFocus ? Theme.fg : ascii.checked ? Theme.accent : Theme.line
            }
        }
        WallpaperComboBox {
            widthSample: WidgetPrefs.label("Без фильтра", "No filter")
            Accessible.name: WidgetPrefs.label("Фильтр обоев", "Wallpaper filter")
            model: editor.options.map(option => option[1])
            currentIndex: editor.options.findIndex(option => option[0] === editor.effect)
            onActivated: index => { editor.effect = editor.options[index][0]; editor.edited() }
        }
        RowLayout {
            Layout.fillWidth: true
            visible: editor.effect !== "none"
            Controls.Slider {
                id: amount
                Accessible.name: WidgetPrefs.label("Сила фильтра", "Filter strength")
                Layout.fillWidth: true
                from: 0; to: 100; stepSize: 1
                value: editor.strength
                onMoved: {
                    editor.strength = Math.round(value)
                    if (!pressed) editor.edited()
                }
                onPressedChanged: if (!pressed) editor.edited()
                background: Rectangle {
                    x: amount.leftPadding; y: (amount.height - height) / 2
                    width: amount.availableWidth; height: 3; color: Theme.line
                    Rectangle { width: parent.width * amount.visualPosition; height: parent.height; color: Theme.accent }
                }
                handle: Rectangle {
                    x: amount.leftPadding + amount.visualPosition * (amount.availableWidth - width)
                    y: (amount.height - height) / 2
                    implicitWidth: 8; implicitHeight: 14; color: Theme.accent
                }
            }
            Text { text: editor.strength + "%"; color: Theme.muted; font.family: Theme.mono }
        }
    }
}
