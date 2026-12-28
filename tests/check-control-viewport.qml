import QtQuick

Timer {
    required property var host
    required property var navigation
    required property var view
    required property var column
    property int step: 0
    property var fonts
    interval: 230
    repeat: true
    running: true
    function find(name) {
        navigation.destination = name
        return navigation.findItem(column)
    }
    function reveal(item) {
        const panel = view.contentItem
        const y = item.mapToItem(column, 0, 0).y
        panel.contentY = Math.min(y, panel.contentHeight - panel.height)
    }
    function check(value, label) {
        if (!value) { Qt.quit(); throw new Error(label) }
    }
    onTriggered: {
        switch (step++) {
        case 0:
            check(WidgetPrefs.interfaceFont === WidgetPrefs.defaultFont, "missing family fallback")
            check(!find("asciiPreview").ticking, "hidden animation")
            reveal(find("asciiPreview"))
            break
        case 1:
            check(find("asciiPreview").ticking, "visible animation")
            host.minimized = true
            break
        case 2:
            check(!find("asciiPreview").ticking, "minimized animation")
            host.minimized = false
            view.contentItem.contentY = 0
            break
        case 3:
            check(!find("asciiPreview").ticking, "animation after scrolling back")
            host.goTo("openrgb")
            break
        case 4:
            check(find("jump-openrgb").inViewport, "keyboard in view")
            check(!find("asciiWallpaperPreview"), "wallpaper below viewport")
            host.goTo("wallpaper")
            break
        case 5:
            check(!find("jump-openrgb").inViewport, "stop keyboard queries")
            check(!!find("asciiWallpaperPreview"), "show wallpaper preview after scrolling")
            host.goTo("font")
            break
        case 6:
            find("fontPicker").checked = true
            break
        case 7:
            fonts = find("fontList")
            check(fonts.count > 0 && fonts.count === fonts.families.length, "font catalog")
            const family = fonts.families[0]
            find("fontSearch").text = family
            check(fonts.count > 0 && fonts.model.includes(family), "font filter")
            WidgetPrefs.save("interfaceFont", family)
            check(WidgetPrefs.interfaceFont === family, "custom family")
            find("fontPicker").checked = false
            break
        case 8:
            check(!fonts.count && !fonts.families.length, "release closed picker")
            host.goTo("resources")
            break
        case 9:
            check(find("jump-resources").monitoring, "visible monitor")
            host.minimized = true
            break
        case 10:
            check(!find("jump-resources").monitoring, "monitor when minimized")
            host.minimized = false
            break
        case 11:
            check(find("jump-resources").monitoring, "resume monitor")
            console.log("Control viewport checks passed")
            Qt.quit()
        }
    }
}
