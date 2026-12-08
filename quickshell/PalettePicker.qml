import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io

ColumnLayout {
    id: picker
    required property string imagePath
    property string preset: Wallpaper.savedPreset
    readonly property var cyberpunk: ({
        "Arasaka": "Графит, холодный белый и алый",
        "Afterlife": "Индиго, бирюзовые рамки и фиолетовый",
        "Amber Terminal": "Тёмный янтарный терминал",
        "Icebreaker": "Ледяной голубой и мягкий розовый"
    })
    readonly property bool fixedMode: Object.keys(cyberpunk).includes(preset)
    readonly property string lookupKey: fixedMode ? "--fixed" : imagePath
    property var schemes: null
    property string loadedPath: ""
    property string error: ""
    readonly property var scheme: loadedPath === lookupKey ? schemes?.[preset] : null
    readonly property var descriptions: ({
        Auto: "Исходные цвета pywal",
        Soft: "Мягкие пастельные акценты",
        Vibrant: "Усиленная насыщенность",
        Undertone: "Приглушённый оттенок из второстепенных цветов",
        Shadows: "Акцент из тёмных деталей",
        Complement: "Противоположные оттенки на цветовом круге",
        Negative: "Инвертирует акценты, сохраняя тёмный фон и цвет текста",
        Duotone: "Переходы между двумя цветами обоев",
        Split: "Два встречных сдвига оттенка",
        Glacier: "От стального синего до ледяной бирюзы",
        Amber: "От медного до светлого янтаря"
    })
    function applyWallpaper(path) {
        Wallpaper.setWallpaper(path, preset, filterEditor.effect, filterEditor.strength)
    }
    function choosePreset(value) {
        preset = value
        if ((!imagePath && fixedMode) ||
                (imagePath === Wallpaper.current && imagePath && !Wallpaper.changingWallpaper))
            Wallpaper.setPalette(value)
        else if (imagePath)
            applyWallpaper(imagePath)
    }
    function load() {
        if (!lookupKey || worker.running) return
        error = ""
        worker.path = lookupKey
        worker.exec([Quickshell.shellPath("kiroshi-palette"), lookupKey])
    }
    onLookupKeyChanged: debounce.restart()
    Component.onCompleted: debounce.restart()
    Timer { id: debounce; interval: 150; onTriggered: picker.load() }
    Process {
        id: worker
        property string path
        stdout: SplitParser {
            onRead: line => {
                if (worker.path !== picker.lookupKey) return
                try {
                    picker.schemes = JSON.parse(line)
                    picker.loadedPath = worker.path
                } catch (e) { picker.error = "Не удалось прочитать палитру" }
            }
        }
        onExited: code => {
            if (path !== picker.lookupKey) debounce.restart()
            else if (code !== 0) picker.error = "Не удалось извлечь цвета из картинки"
        }
    }
    WallpaperFilter { id: filterEditor; Layout.fillWidth: true; visible: !picker.fixedMode; imagePath: visible ? picker.imagePath : ""; onEdited: if (picker.imagePath) picker.applyWallpaper(picker.imagePath) }
    RowLayout {
        Layout.fillWidth: true
        spacing: 8
        WallpaperComboBox {
            widthSample: "Киберпанк"
            Accessible.name: "Источник палитры"
            model: ["Из обоев", "Киберпанк"]
            currentIndex: picker.fixedMode ? 1 : 0
            onActivated: index => {
                if (index !== (picker.fixedMode ? 1 : 0))
                    picker.choosePreset(index === 1 ? "Arasaka" : "Auto")
            }
        }
        WallpaperComboBox {
            widthSample: picker.fixedMode ? "Amber Terminal" : "Complement"
            Accessible.name: "Палитра"
            model: Object.keys(picker.fixedMode ? picker.cyberpunk : picker.descriptions)
            currentIndex: model.indexOf(picker.preset)
            onActivated: index => picker.choosePreset(model[index])
        }
        Text {
            Layout.fillWidth: true
            text: picker.error || (picker.fixedMode ? picker.cyberpunk : picker.descriptions)[picker.preset]
            elide: Text.ElideRight
            font.family: Theme.mono
            color: picker.error ? Theme.warn : Theme.muted
        }
    }
    RowLayout {
        Layout.fillWidth: true
        spacing: 2
        Repeater {
            model: picker.scheme ? [picker.scheme.special.background, picker.scheme.special.foreground,
                ...(picker.fixedMode ? [4,8,1,2,3,5,6] : [4,1,2,3,5,6]).map(i => picker.scheme.colors["color" + i])] : []
            Rectangle {
                required property string modelData
                Layout.fillWidth: true
                implicitHeight: 19
                color: modelData
                border.color: Theme.line
            }
        }
        Text {
            visible: !picker.scheme && !picker.error
            text: picker.imagePath ? "Подбираем цвета…" : "Выбери обои"
            color: Theme.dim
        }
    }
}
