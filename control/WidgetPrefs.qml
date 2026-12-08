pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

QtObject {
    id: prefs
    readonly property var catalog: [
        ["cpu","История CPU",3], ["packets","Исходящие пакеты",3], ["ram","Память",3],
        ["radar","Радар сети",4], ["heat","Термокарта CPU",2], ["disk","Дисковая лента",4],
        ["tags","Орбиты тегов",1], ["moon","Лунный терминал",2], ["music","Спектр музыки",1],
        ["events","Лента событий",4]
    ]
    readonly property var positions: ["Скрыт","Сверху слева","Сверху справа","Снизу слева","Снизу справа"]
    property var values: ({})
    readonly property string powerMode: ["ultra","eco","balanced","performance"].includes(values.powerMode) ? values.powerMode : "balanced"
    readonly property bool ultraSaving: powerMode === "ultra"
    readonly property bool savingPower: ultraSaving || powerMode === "eco"
    function interval(normal, panel) {
        if (ultraSaving) return Math.max(normal, panel ? 5 : 60)
        if (savingPower) return Math.max(normal, panel ? 3 : 30)
        if (powerMode === "performance") return panel ? 1 : Math.min(normal, 2)
        return normal
    }
    property string message: ""
    function position(item) {
        const n = values[item[0]]
        return Number.isInteger(n) && n >= 0 && n <= 4 ? n : item[2]
    }
    function enabled(key) { return !ultraSaving && position(catalog.find(item => item[0] === key)) > 0 }
    readonly property string accent: /^#[a-f0-9]{6}$/i.test(values.accent || "") ? values.accent : ""
    readonly property real opacity: [0.6,0.8,1].includes(values.opacity) ? values.opacity : 0.8
    function save(key, value) {
        const next = Object.assign({}, values)
        next[key] = value
        storage.setText(JSON.stringify(next, null, 2))
        values = next
    }
    readonly property FileView storage: FileView {
        path: (Quickshell.env("XDG_CONFIG_HOME") || Quickshell.env("HOME") + "/.config") + "/kiroshi-control.json"
        blockAllReads: true
        blockWrites: true
        atomicWrites: true
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: {
            try {
                const data = JSON.parse(text())
                if (data && typeof data === "object" && !Array.isArray(data)) prefs.values = data
            } catch(e) { prefs.message = "Не удалось прочитать настройки" }
        }
        onSaveFailed: prefs.message = "Не удалось записать настройки"
        onSaved: prefs.message = ""
    }
}
