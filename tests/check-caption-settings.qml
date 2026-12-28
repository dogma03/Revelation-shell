import QtQuick

Timer {
    required property var host
    required property var navigation
    required property var column
    property int step: 0
    property int ticks: 0
    interval: 110
    running: true
    repeat: true
    function find(key) {
        navigation.destination = key
        return navigation.findItem(column)
    }
    function verify(value, message) { if (!value) throw new Error(message) }
    function choose(key, i) {
        const box = find(key)
        box.currentIndex = i
        box.activated(i)
    }
    function run() {
        if (++ticks > 80) throw new Error("stuck at "+step)
        const page = find("jump-captions")
        if (!page || !page.inViewport) return
        const toggle = find("captionToggle")
        switch (step) {
        case 0:
            if (!page.info || !find("captionPreview")?.enabled) return
            verify(!toggle.enabled && !page.installing && !page.info.ready, "opt in")
            verify(find("captionSource").count === 2 && page.selected === -1, "do not guess which app")
            verify(find("captionTarget").currentText === "Русский", "Russian default")
            verify(find("captionLanguage").count === WidgetPrefs.captionLanguages.length, "all languages labeled")
            find("captionPreview").clicked()
            choose("captionSource", 1)
            choose("captionLanguage", 1)
            choose("captionSize", 4)
            choose("captionPosition", 2)
            break
        case 1:
            if (!find("captionInstall")?.enabled) return
            verify(WidgetPrefs.captionLanguage === "en" && WidgetPrefs.captionPosition === "top" && WidgetPrefs.captionSize === 34, "preferences")
            verify(page.selected === 1, "choice")
            find("captionInstall").clicked()
            break
        case 2:
            if (!toggle.enabled) return
            verify(page.info.ready && !page.installing && !find("captionInstall"), "models installed")
            verify(page.selected === 0 && find("captionSource").currentText.includes("Firefox"), "follow stream across reorder")
            toggle.clicked()
            break
        case 3:
            if (!page.listening || !toggle.enabled) return
            verify(!find("captionSource").enabled && !find("captionLanguage").enabled && !find("captionTarget").enabled, "locked source while running")
            verify(find("captionSize").enabled && find("captionPosition").enabled && !find("captionPreview"), "live placement controls")
            toggle.clicked()
            break
        case 4:
            if (page.listening || !toggle.enabled) return
            WidgetPrefs.publishShare("sharing")
            break
        case 5:
            verify(!find("captionSource") && !page.chosenKey && !toggle.enabled && !find("captionPreview").enabled, "privacy")
            WidgetPrefs.publishShare("idle")
            WidgetPrefs.save("language","en")
            break
        case 6:
            if (WidgetPrefs.language !== "en") return
            verify(find("captionTarget").currentText === "Russian" && toggle.text === "Start", "English UI")
            console.log("Caption settings passed")
            Qt.quit()
        }
        ++step
    }
    onTriggered: {
        try { run() }
        catch(e) { console.error(e,e.stack); Qt.quit() }
    }
}
