pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

QtObject {
    id: prefs
    readonly property var catalog: [
        ["nowPlaying", prefs.label("Сейчас играет", "Now playing"), 0],
        ["uptime", prefs.label("Время работы системы", "System uptime"), 0],
        ["inbox", prefs.label("Непрочитанные", "Unread notifications"), 0],
        ["yearDots", prefs.label("Год в точках", "Year in dots"), 0],
        ["dayClock", prefs.label("Ритм суток", "Day clock"), 0],
        ["week", prefs.label("Текущая неделя", "This week"), 0],
        ["storage", prefs.label("Домашний раздел", "Home storage"), 0],
        ["swatches", prefs.label("Палитра рабочего стола", "Desktop palette"), 0],
        ["cpu",prefs.label("История ЦП", "CPU history"),3], ["packets",prefs.label("Исходящие пакеты", "Outgoing packets"),3], ["ram",prefs.label("Память", "Memory"),3],
        ["radar",prefs.label("Радар сети", "Network radar"),4], ["heat",prefs.label("Термокарта ЦП", "CPU heatmap"),2], ["disk",prefs.label("Дисковая лента", "Disk activity"),4],
        ["tags",prefs.label("Орбиты тегов", "Tag orbits"),1], ["moon",prefs.label("Лунный терминал", "Lunar terminal"),2], ["music",prefs.label("Спектр музыки", "Music spectrum"),1],
        ["events",prefs.label("Лента событий", "Event feed"),4],
        ["battery",prefs.label("Автономность", "Battery runtime"),0],
        ["wifi",prefs.label("Подключение Wi-Fi", "Wi-Fi connection"),0],
        ["updates",prefs.label("Обновления пакетов", "Package updates"),0]
    ]
    readonly property var positions: [prefs.label("Скрыт", "Hidden"),prefs.label("Сверху слева", "Top left"),prefs.label("Сверху справа", "Top right"),prefs.label("Снизу слева", "Bottom left"),prefs.label("Снизу справа", "Bottom right")]
    readonly property var barDefaults: ([["brand", "tags", "title"], [], ["media", "volume", "mic", "cpu", "mem", "battery", "tray", "layout", "wifi", "bluetooth", "notifications", "clock", "wallpaper", "power"], ["cursor", "updates"]])
    readonly property var barNames: ({
        updates: label("Обновления пакетов", "Package updates"),
        brand: label("Логотип и лаунчер", "Logo and launcher"),
        tags: label("Рабочие пространства", "Workspaces"),
        title: label("Заголовок окна", "Window title"),
        media: label("Плеер", "Media player"),
        volume: label("Громкость", "Volume"),
        mic: label("Микрофон", "Microphone"),
        cpu: label("Процессор", "CPU"),
        mem: label("Память", "Memory"),
        battery: label("Батарея", "Battery"),
        tray: label("Системный трей", "System tray"),
        layout: label("Раскладка", "Keyboard layout"),
        wifi: label("Wi-Fi", "Wi-Fi"),
        bluetooth: label("Bluetooth", "Bluetooth"),
        notifications: label("Уведомления", "Notifications"),
        clock: label("Дата и время", "Date and time"),
        wallpaper: label("Обои", "Wallpaper"),
        power: label("Питание", "Power"),
        cursor: label("Мигающий курсор", "Blinking cursor")
    })
    readonly property var barZones: [label("Слева", "Left"), label("В центре", "Center"), label("Справа", "Right"), label("Скрыто", "Hidden")]
    readonly property var barGroups: {
        const source = values.barGroups
        if (!Array.isArray(source) || source.length !== 4 || !source.every(Array.isArray)) return barDefaults
        const seen = new Set()
        const groups = source.map(group => group.filter(key => {
            if (!Object.keys(barNames).includes(key) || seen.has(key)) return false
            seen.add(key)
            return true
        }))
        barDefaults.forEach((group, i) => group.forEach(key => { if (!seen.has(key)) groups[i].push(key) }))
        return groups
    }
    readonly property string barFrame: ["outline", "rounded"].includes(values.barFrame) ? values.barFrame : "flat"
    readonly property string barStyle: ["compact","spacious"].includes(values.barStyle) ? values.barStyle : "classic"
    readonly property var barSlots: {
        const slots = {}
        barGroups.forEach((group, zone) => group.forEach((key, i) => slots[key] = zone * zoneStride + i * 3 + 1))
        return slots
    }
    readonly property int zoneStride: Object.keys(barNames).length * 3 + 1
    function moveModule(key, zone, offset) {
        const index = barGroups[zone].indexOf(key)
        placeModule(key, zone, index < 0 ? barGroups[zone].length : index + offset + (offset > 0 ? 1 : 0))
    }
    // insertion is the gap in the destination list before removing the source.
    function placeModule(key, zone, insertion) {
        const groups = barGroups.map(group => group.slice())
        const from = groups.findIndex(group => group.includes(key))
        if (from < 0 || zone < 0 || zone > 3) return
        const index = groups[from].indexOf(key)
        groups[from].splice(index, 1)
        const to = Math.max(0, Math.min(groups[zone].length, insertion - (from === zone && index < insertion ? 1 : 0)))
        if (from === zone && index === to) return
        groups[zone].splice(to, 0, key)
        save("barGroups", groups)
    }
    readonly property var conditionalModules: Array.isArray(values.conditionalModules) ? values.conditionalModules : []
    function conditional(key) { return conditionalModules.includes(key) }
    function setConditional(key, enabled) {
        const next = conditionalModules.filter(item => item !== key)
        if (enabled) next.push(key)
        save("conditionalModules", next)
    }
    function moduleAssigned(key) { return barSlots[key] < zoneStride * 3 }
    function showWhen(key, needed) { return conditional(key) ? needed : !minimalBar }
    property var values: ({})
    readonly property bool asciiWallpaper: values.asciiWallpaper === true
    readonly property bool rotateWallpaper: values.rotateWallpaper === true
    readonly property bool autoHideBar: values.autoHideBar === true
    readonly property bool minimalBar: values.minimalBar === true
    readonly property string language: values.language === "en" ? "en" : "ru"
    readonly property var locale: Qt.locale(language === "en" ? "en_US" : "ru_RU")
    function label(ru, en) { return language === "en" ? en : ru }
    readonly property string powerMode: ["ultra","eco","balanced","performance"].includes(values.powerMode) ? values.powerMode : "balanced"
    readonly property bool ultraSaving: powerMode === "ultra"
    readonly property bool desktopWidgetsEnabled: !minimalBar && !ultraSaving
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
    readonly property var widgetZones: {
        const order = Array.isArray(values.widgetOrder) ? values.widgetOrder : []
        const ordered = catalog.slice().sort((a, b) => {
            const left = order.indexOf(a[0])
            const right = order.indexOf(b[0])
            if (left < 0 && right < 0) return catalog.indexOf(a) - catalog.indexOf(b)
            return (left < 0 ? order.length : left) - (right < 0 ? order.length : right)
        })
        return positions.map((_, zone) => ordered.filter(item => position(item) === zone))
    }
    function placeWidget(key, zone, insertion) {
        const groups = widgetZones.map(items => items.map(item => item[0]))
        const from = groups.findIndex(items => items.includes(key))
        if (from < 0 || !groups[zone]) return
        const index = groups[from].indexOf(key)
        groups[from].splice(index, 1)
        if (from === zone && index < insertion) insertion--
        if (from === zone && index === insertion) return
        groups[zone].splice(insertion, 0, key)
        saveValues({[key]: zone, widgetOrder: groups.reduce((all, group) => all.concat(group), [])})
    }
    function resetWidgets() {
        const defaults = {widgetOrder: []}
        for (const item of catalog) defaults[item[0]] = item[2]
        saveValues(defaults)
    }
    function enabled(key) { return desktopWidgetsEnabled && position(catalog.find(item => item[0] === key)) > 0 }
    readonly property string defaultFont: "JetBrainsMono Nerd Font Mono"
    readonly property var installedFonts: Qt.fontFamilies()
    readonly property string interfaceFont: typeof values.interfaceFont === "string"
        && installedFonts.includes(values.interfaceFont) ? values.interfaceFont : defaultFont
    readonly property string accent: /^#[a-f0-9]{6}$/i.test(values.accent || "") ? values.accent : ""
    readonly property real opacity: [0.6,0.8,1].includes(values.opacity) ? values.opacity : 0.8
    onLanguageChanged: Qt.uiLanguage = language
    Component.onCompleted: {
        storage.reload()
        Qt.uiLanguage = language
    }
    function save(key, value) { saveValues({[key]: value}) }
    function saveValues(changes) {
        storage.reload()
        let next
        try {
            next = JSON.parse(storage.text() || "{}")
            if (!next || typeof next !== "object" || Array.isArray(next)) throw new Error()
        } catch (error) {
            message = label("Не удалось прочитать настройки", "Could not read settings")
            return
        }
        Object.assign(next, changes)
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
            } catch(e) { prefs.message = prefs.label("Не удалось прочитать настройки", "Could not read settings") }
        }
        onSaveFailed: prefs.message = prefs.label("Не удалось записать настройки", "Could not save settings")
        onSaved: prefs.message = ""
    }
}
