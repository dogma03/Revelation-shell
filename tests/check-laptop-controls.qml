import QtQuick

Timer {
    required property var host
    required property var navigation
    required property var column
    property int step: 0
    interval: 160
    running: true
    repeat: true
    function find(key) {
        navigation.destination = key
        return navigation.findItem(column)
    }
    function check(value, what) { if (!value) throw new Error(step + " " + what) }
    onTriggered: {
        const page = find("wakeups")
        switch (step++) {
        case 0:
            check(host.page === 9 && page && !page.collecting && !page.report, "no background test")
            find("wakeSeconds5").clicked()
            find("measureWakeups").clicked()
            check(page.collecting && page.seconds === 5,"test started")
            break
        case 1:
            find("measureWakeups").clicked()
            check(!page.collecting,"cancelled")
            break
        case 2:
            check(!page.report,"cancel suppressed partial results")
            find("measureWakeups").clicked()
            break
        case 3: break
        case 4:
            check(!page.collecting && page.rows[0]?.name === "example", "read report")
            WidgetPrefs.save("language","en")
            break
        case 5:
            check(find("measureWakeups").text === "Measure again", "English")
            find("measureWakeups").clicked()
            break
        case 6: break
        case 7:
            check(!page.collecting && page.previousIdle?.percent === 87.5, "keep previous idle reading")
            host.goTo("lid")
            break
        case 8:
            const lid = find("jump-lid")
            check(lid.checked && WidgetPrefs.sleepOnLid, "default lid setting")
            lid.checked = false
            lid.clicked()
            check(!WidgetPrefs.sleepOnLid, "disabled lid setting")
            host.goTo("lifetime")
            break
        case 9:
            check(!!find("widget-lifetime"),"ASCII widget")
            WidgetPrefs.placeWidget("lifetime",3,0)
            break
        case 10:
            check(!!find("clearLifetime") && WidgetPrefs.enabled("lifetime"),"history controls")
            console.log("Laptop controls passed")
            Qt.quit()
        }
    }
}
