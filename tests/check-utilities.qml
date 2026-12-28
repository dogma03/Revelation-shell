import QtQuick

Timer {
    required property var host
    required property var navigation
    required property var column
    property int step: 0
    property int ticks: 0
    interval: 130
    running: true
    repeat: true
    function find(key) {
        navigation.destination = key
        return navigation.findItem(column)
    }
    function verify(value, label) { if (!value) throw new Error(label) }
    function run() {
        if (++ticks > 65) throw new Error("stuck at step "+step)
        const monitor = find("jump-ddc")
        if (monitor?.busy) return
        switch (step) {
        case 0:
            if (!monitor) return
            verify(!monitor.devices.length && !monitor.dataSet, "no automatic probe")
            find("detectMonitors").clicked()
            break
        case 1: {
            const box = find("ddcMonitor")
            verify(box.count === 2 && box.currentIndex === 0 && find("ddcLevel10").value === 30, "first display")
            verify(!find("ddcLevel12"), "unsupported contrast")
            box.currentIndex = 1
            box.activated(1)
            break
        }
        case 2:
            verify(find("ddcMonitor").currentIndex === 1 && find("ddcLevel12").to === 255, "second display")
            find("detectMonitors").clicked()
            break
        case 3:
            verify(find("ddcMonitor").currentIndex === 1, "keep selected monitor after refresh")
            verify(!find("ddcSet10").enabled, "unchanged value")
            find("ddcLevel10").value = 68
            verify(find("ddcSet10").enabled, "pending value")
            find("ddcSet10").clicked()
            break
        case 4: {
            verify(monitor.status === "ok" && !find("ddcSet10").enabled, "level applied")
            const inputs = find("ddcInput")
            verify(inputs.currentIndex === 0 && !find("ddcSwitch").enabled, "active input")
            inputs.currentIndex = 1
            inputs.activated(1)
            find("ddcSwitch").clicked()
            verify(monitor.confirmInput?.value === 17 && !monitor.writing, "confirm input")
            find("ddcConfirm").clicked()
            break
        }
        case 5:
            verify(monitor.status === "sent" && !monitor.devices.length, "clear after switch")
            host.goTo("deleted")
            break
        case 6:
            if (!find("jump-deleted")) return
            verify(!find("jump-deleted").report, "no automatic scan")
            find("scanDeleted").clicked()
            break
        case 7:
            if (!find("jump-deleted").report) return
            verify(find("jump-deleted").report.count === 1, "file report")
            WidgetPrefs.publishShare("sharing")
            break
        case 8:
            verify(!find("jump-deleted").report && !find("scanDeleted").enabled, "privacy")
            WidgetPrefs.publishShare("idle")
            host.goTo("scrollshot")
            break
        case 9:
            if (!find("jump-scrollshot")) return
            verify(!!find("tool-scroll"), "scrolling screenshot")
            console.log("Control utilities passed")
            Qt.quit()
        }
        ++step
    }
    onTriggered: {
        try { run() }
        catch(e) { console.error(e,e.stack); Qt.quit() }
    }
}
