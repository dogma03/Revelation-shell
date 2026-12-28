// Instantiated only inside a private Control window by test_system_center.py.
import QtQuick

Timer {
    required property var host
    required property var navigation
    required property var column
    property int step: 0
    property int waits: 0
    interval: 130
    running: true
    repeat: true
    function find(key) {
        navigation.destination = key
        return navigation.findItem(column)
    }
    function check(value, what) {
        if (!value) throw new Error("step " + step + " " + what)
    }
    function waitFor(value, what) {
        if (value) { waits = 0; return false }
        check(waits++ < 15, what)
        step--
        return true
    }
    function click(key) {
        const button = find(key)
        check(button && button.enabled, "missing or disabled " + key)
        button.clicked()
    }
    onTriggered: {
        const session = find("sessionEditor")
        switch (step++) {
        case 0:
            if (waitFor(session?.dataSet?.revision,"keyboard data")) break
            check(host.page === 9 && session.assigned[0]?.detail === "demo", "shortcut deep link")
            check(session.description({preset:"scroll"}) === WidgetPrefs.label("Длинный снимок","Scrolling screenshot")
                && session.names.switch_keyboard_layout === WidgetPrefs.label("Смена раскладки","Next keyboard layout")
                && session.names.togglefullscreen === WidgetPrefs.label("Полный экран","Toggle fullscreen")
                && session.names.togglefloating === WidgetPrefs.label("Плавающее окно","Toggle floating"), "shortcut labels")
            click("editShortcut")
            click("key-T")
            check(!find("moveShortcut").enabled, "conflict not blocked")
            click("key-K")
            click("moveShortcut")
            break
        case 1:
            if (waitFor(session.messageCode === "saved","move binding")) break
            check(session.assigned[0]?.detail === "demo", "moved shortcut")
            click("undoSession")
            break
        case 2:
            if (waitFor(session.messageCode === "undo", "undo binding")) break
            check(!session.assigned.length, "undo failed")
            click("tab-autostart")
            break
        case 3:
            if (waitFor(session?.apps?.length, "apps list")) break
            check(!find("startup-2").enabled, "core startup protection")
            click("addStartup")
            break
        case 4:
            if (waitFor(session?.dataSet?.startup?.length === 2, "add login item")) break
            click("startup-"+session.dataSet.startup[1].line)
            break
        case 5:
            if (waitFor(session?.dataSet?.startup?.[1]?.enabled === false, "disable login item")) break
            click("tab-boot")
            break
        case 6:
            if (waitFor(find("bootReport")?.report?.user?.ok, "boot report")) break
            check(find("bootReport").rows[1].ms === 3250, "critical chain")
            find("bootReport").user = true
            click("bootApps")
            check(find("bootReport").rows[0].unit === "app-test@autostart.service","app timings")
            click("tab-background")
            break
        case 7:
            if (waitFor(find("backgroundApps")?.report?.ok, "background report")) break
            click("backgroundTracking")
            check(WidgetPrefs.backgroundTracking, "tracking opt-in")
            WidgetPrefs.publishShare("sharing")
            break
        case 8:
            check(!find("backgroundApps"), "private page while presenting")
            WidgetPrefs.publishShare("idle")
            break
        case 9:
            if (waitFor(find("backgroundApps")?.report?.tracking,"resume tracking")) break
            click("tab-temperatures")
            break
        case 10:
            if (waitFor(find("temperatures")?.devices.length === 2, "sensor results")) break
            click("thermalMonitoring")
            click("thermalAlerts")
            click("ssdHigher")
            check(WidgetPrefs.thermalMonitoring && !WidgetPrefs.thermalAlerts && WidgetPrefs.heatLimit("ssd") === 71, "temperature controls")
            WidgetPrefs.save("language","en")
            break
        case 11:
            check(find("tab-compare").text === "Power test", "language switch")
            click("tab-compare")
            break
        case 12:
            if (waitFor(find("powerTest")?.complete,"power data")) break
            check(find("powerTest").diff(find("powerTest").a.settings,find("powerTest").b.settings).includes("widgets"), "config comparison")
            click("startB")
            break
        case 13:
            if (waitFor(find("powerTest")?.measuring,"start B")) break
            host.goTo("mouse")
            break
        case 14:
            check(host.page === 5 && !!find("jump-mouse"), "mouse page")
            find("mouse-right").activated(3)
            check(WidgetPrefs.barMouse.clock.right === "calendar", "right click")
            find("mouse-up").activated(1)
            check(WidgetPrefs.barMouse.clock.up === "off" && WidgetPrefs.barMouse.clock.right === "calendar", "independent mappings")
            click("mouseReset")
            check(!WidgetPrefs.barMouse.clock, "reset")
            host.goTo("shortcuts")
            break
        case 15:
            if (waitFor(session?.dataSet?.revision, "return to shortcut map")) break
            check(session.assigned[0]?.key === "R", "edited file on return")
            console.log("System center checks passed")
            Qt.quit()
        }
    }
}
