// test_efficiency.py instantiates this timer inside a private Control window.
import QtQuick

Timer {
    required property var host
    required property var navigation
    required property var view
    required property var column
    property int step: 0
    interval: 190
    running: true
    repeat: true
    function find(key) {
        navigation.destination = key
        return navigation.findItem(column)
    }
    function verify(value, label) { if (!value) throw new Error(label) }
    onTriggered: {
        switch (step++) {
        case 0:
            verify(host.page === 1 && !!find("paletteInput"), "deep link")
            verify(view.contentItem.contentY > 0, "deep scroll")
            find("paletteInput").text = "unsubmitted"
            host.goTo("forecast")
            break
        case 1:
            find("forecastTime").text = "17:24"
            host.goTo("safety")
            break
        case 2:
            verify(!!find("jump-safety"), "shell page")
            host.goTo("bar")
            break
        case 3:
            for (const zone of [0,2]) {
                const row = find("bar-zone-"+zone)
                const widths = row.keys.map(k => find("module-"+k).width)
                verify(Math.abs(row.rowWidth - widths.reduce((x,y)=>x+y,0) - 2*(widths.length-1)) < 1,
                       "preview geometry")
            }
            host.goTo("desktop")
            break
        case 4:
            verify(!!find("widget-zone-1"), "widget editor")
            host.goTo("ascii")
            break
        case 5:
            verify(!!find("asciiCustom"), "ASCII")
            host.goTo("tools")
            break
        case 6:
            verify(!!find("presenting"), "tools")
            host.goTo("resources")
            break
        case 7:
            verify(host.page === 8 && column.height > 80, "resources")
            host.goTo("stalls")
            break
        case 8:
            verify(!!find("stallLogging"), "diagnostics")
            WidgetPrefs.save("language","en")
            host.goTo("motion")
            break
        case 9:
            verify(find("paletteInput").text === "unsubmitted", "preserve pending palette")
            host.goTo("forecast")
            break
        case 10:
            verify(find("forecastTime").text === "17:24", "preserve battery draft")
            console.log("Control efficiency checks passed")
            Qt.quit()
        }
    }
}
