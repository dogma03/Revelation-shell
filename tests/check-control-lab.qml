// test_control_lab.py supplies isolated helpers, display and preferences.
import QtQuick

Timer {
    required property var host
    required property var column
    required property var navigation
    property int step: 0
    interval: 245
    running: true
    repeat: true
    function find(key) {
        navigation.destination = key
        return navigation.findItem(column)
    }
    function check(value,label) { if (!value) throw new Error(label) }
    function click(key) {
        const item = find(key)
        check(!!item && item.enabled,key)
        item.click()
    }
    onTriggered: {
        let editor
        switch(step++) {
        case 0:
            editor = find("jump-panels")
            check(host.page === 5 && !!editor && !find("module-clock"),"editor navigation")
            click("editPanel-battery")
            editor.move("history",0)
            click("toggle-time")
            break
        case 1:
            editor = find("jump-panels")
            check(editor.config.order[0] === "history" && editor.config.hidden.includes("time"),"reorder and hide")
            check(!find("toggle-charge").enabled,"charge always available")
            click("editPanel-actions")
            editor.move("shutdown",0)
            click("toggle-reboot")
            check(WidgetPrefs.values.panelContents.battery.order[0] === "history","separate layouts")
            click("resetPanel")
            check(!WidgetPrefs.values.panelContents.actions,"independent reset")
            host.goTo("mousebattery")
            break
        case 2:
            check(!WidgetPrefs.moduleAssigned("mouseBattery"),"optional by default")
            click("mouseBatteryToggle")
            click("mouseBatteryProbe")
            break
        case 3:
            check(WidgetPrefs.moduleAssigned("mouseBattery") && !!find("module-mouseBattery"),"bar preview")
            check(find("barPreview").mouseLabel === "63%","measured battery in preview")
            const sample = find("mouseBatterySample")
            check(sample?.text === "63%" && sample.width <= find("module-mouseBattery").width,
                  "mouse icon with percentage fits the preview")
            check(WidgetPrefs.barGroups[2].indexOf("mouseBattery") === WidgetPrefs.barGroups[2].indexOf("battery")+1,"battery group")
            click("mouseBatteryToggle")
            host.goTo("growth")
            break
        case 4:
            check(!WidgetPrefs.moduleAssigned("mouseBattery"),"hidden again")
            click("growthToggle")
            break
        case 5:
            check(find("memoryGrowth").report.flagged === 1,"memory results")
            click("tab-orphans")
            break
        case 6:
            check(!find("reviewOrphans").enabled,"nothing preselected")
            click("pkg-sample")
            click("reviewOrphans")
            check(find("orphanManager").review && !find("pkg-sample").enabled,"explicit review")
            click("tab-smart")
            break
        case 7:
            check(find("diskHealth").drive.id === "nvme0n1","local disk")
            click("readSmart")
            break
        case 8:
            check(find("diskHealth").metric("used") === "8%","report")
            WidgetPrefs.save("language","en")
            host.goTo("tree")
            break
        case 9:
            check(host.treeView && find("showTree").marked,"tree navigation")
            const view = find("jump-resources")
            view.disk = {path:"/fake",bytes:1024,entries:[{name:"dir",bytes:1024,url:"file:///dir",children:[
                {name:"file",bytes:512,url:""}]}]}
            check(find("diskTree").count === 2,"initial branch expanded")
            view.expanded = []
            check(find("diskTree").count === 1,"collapsed tree")
            WidgetPrefs.save("presenting",true)
            check(!view.disk,"tree data cleared")
            WidgetPrefs.save("presenting",false)
            host.goTo("emblem")
            break
        case 10:
            check(find("emblemSample").text.split("\n").every(row => row.length === 31),"emblem grid")
            click("asciiLockMark")
            check(WidgetPrefs.ascii("asciiLockMark"),"lock enabled")
            check(!find("asciiPhoto").enabled && find("choosePhoto").text === "Choose photo","photo control")
            host.goTo("panels")
            break
        case 11:
            click("editPanel-battery")
            check(find("jump-panels").config.order[0] === "history","panel edits persisted")
            console.log("Control lab OK")
            Qt.quit()
        }
    }
}
