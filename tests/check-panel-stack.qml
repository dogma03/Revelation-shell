import QtQuick
import QtQuick.Layouts
import Quickshell
import "PanelCatalog.js" as Catalog

ShellRoot {
    Bar { id: bar; modelData: Quickshell.screens[0]; implicitWidth: 1440 }
    AudioPanel { id: audio; visible: true; implicitWidth: 800; implicitHeight: 640 }
    MediaPanel { id: media; visible: true; implicitWidth: 800; implicitHeight: 640; origin: Quickshell.screens[0]; titleX: 20 }
    FloatingWindow {
        id: win
        implicitWidth: 640
        implicitHeight: 720
        visible: true
        color: Theme.surface
        PowerContent { id: power; width: 360 }
        CalendarContent { id: calendar; width: 290 }
        SysContent { id: system; width: 410 }
        WifiContent { id: wifi; width: 360 }
        BtContent { id: bt; width: 360 }
        BatteryContent { id: battery; width: 360 }
        CaptureContent { id: capture; width: 360 }
        NotifyContent { id: notifications; width: 360 }
        WallpaperContent { id: wallpaper; width: 590 }
        property var panels: [power,calendar,system,wifi,bt,battery,capture,notifications,wallpaper,audio.testBody,media.testBody]
        readonly property var stats: Sys.telemetry

        function check(value,reason) {
            if (!value) throw new Error(reason)
        }
        function find(parent, name) {
            if (parent.objectName === name) return parent
            for (const child of parent.children) {
                const found = find(child, name)
                if (found) return found
            }
            return null
        }
        function verifyPowerIcons() {
            const grid = blocks(power).find(child => child.item?.icon)?.item
            check(!!grid,"ASCII action grid")
            for (const action of power.items) {
                const icon = find(grid,"powerIcon-"+action.label)
                check(icon?.horizontalAlignment === Text.AlignLeft, "preserve spaces for "+action.label)
                check(Math.abs(icon.x*2+icon.width-icon.parent.width) <= 1, "center "+action.label)
                const columns = icon.text.indexOf("\n")
                for (let i=0; i<12; ++i) {
                    grid.frame = i
                    for (const hover of [false,true]) {
                        const rows = grid.icon(action.label,hover).split("\n")
                        check(rows.length === 4 && rows.every(row => row.length === columns),
                              "fixed columns for "+action.label+" frame "+i)
                    }
                }
            }
        }
        function blocks(panel) {
            return Array.from(panel.children).filter(c => c.visible && c.height > 0)
                .sort((a,b) => a.Layout.row-b.Layout.row)
        }
        function verifyLayout(panel, onlyRequired) {
            const children = blocks(panel)
            const label = panel.panelKey
            check(panel.implicitHeight > 0 && panel.implicitHeight < 715 && children.length > 0, label+" height "+panel.implicitHeight)
            let end = 0, last = -1
            for (const child of children) {
                const row = child.Layout.row
                check(row > last && child.y >= end-1, label+" overlap at "+row)
                check(child.y-end <= panel.rowSpacing+8, label+" excessive gap at "+row+" = "+(child.y-end))
                if (onlyRequired && label !== "wifi") {
                    const key = panel.arrangement.order[Math.floor(row/12)]
                    check(Catalog.panels[label].slice(1).find(block => block[0] === key)?.[3],label+" leaked "+key)
                }
                last = row
                end = child.y+child.height
            }
            check(Math.abs(panel.implicitHeight-end) < 9, label+" trailing space")
        }
        function arrange(hide) {
            const contents = {}
            for (const [key,definition] of Object.entries(Catalog.panels)) {
                const order = definition.slice(1).map(block => block[0]).reverse()
                const hidden = hide ? order.filter(id => key !== "wifi" || id !== "list") : []
                contents[key] = {order, hidden, compact:hide}
            }
            WidgetPrefs.save("panelContents",contents)
        }

        Timer {
            property int step: 0
            interval: 220
            running: true
            repeat: true
            onTriggered: {
                switch (step++) {
                case 0:
                    win.check(!win.stats.mouse.watching && !win.stats.watchMemory,"opt-in")
                    Sys.volume.pct = 45
                    system.processRows = [{cpu:"0",mem:"4",name:"test"}]
                    Wallpaper.files = [Quickshell.env("HOME")+"/tile.ppm"]
                    notifications.editingKey = "test"
                    win.check(win.stats.chargeLimit === 80 && win.stats.chargeMinutes === 30 && win.stats.chargeRate === 32, "charge telemetry")
                    WidgetPrefs.placeModule("mouseBattery",2,0)
                    WidgetPrefs.save("memoryTracking",true)
                    break
                case 1:
                    win.check(win.stats.mouse.level === 67 && win.stats.mouse.watching,"shared battery reader")
                    const badge = win.find(bar.contentItem,"mouseBatteryLabel")
                    win.check(badge?.visible && badge.text === "67%" && badge.width >= 16
                              && badge.height <= Theme.barHeight, "mouse icon and charge on the bar")
                    win.check(win.find(badge,"mouseAscii").visible && !win.find(badge,"mouseOutline").visible,
                              "default ASCII mouse")
                    const initialWidth = badge.implicitWidth
                    WidgetPrefs.save("asciiShell",false)
                    win.check(!win.find(badge,"mouseAscii").visible && win.find(badge,"mouseOutline").visible
                              && win.find(badge,"mouseOutline").height < 16 && badge.implicitWidth === initialWidth,
                              "smaller outline and stable layout with ASCII off")
                    WidgetPrefs.save("asciiShell",true)
                    win.check(win.stats.watchMemory && win.stats.growth?.count === 8,"growth sample")
                    const profile = win.find(battery, "batteryProfile")
                    win.check(profile.visible && profile.text.includes(WidgetPrefs.powerNames.balanced), "power mode in battery")
                    profile.click()
                    for (const panel of win.panels) win.verifyLayout(panel,false)
                    win.check(power.items[0]?.label === "lock" && power.items.length === 6,"normal power commands")
                    win.verifyPowerIcons()
                    win.arrange(false)
                    break
                case 2:
                    for (const panel of win.panels) win.verifyLayout(panel,false)
                    win.verifyPowerIcons()
                    win.check(power.items[0]?.label === "shutdown" && power.items[5].cmd[0].endsWith("/lock"),"reordered commands")
                    win.check(win.blocks(calendar)[0].Layout.row === calendar.slot("today"),"calendar reorder")
                    win.check(audio.testBody.shown("volume"),"optional volume")
                    win.arrange(true)
                    WidgetPrefs.save("asciiPower",false)
                    win.stats.history.locked = true
                    break
                case 3:
                    win.check(!win.stats.mouse.watching && !win.stats.watchMemory && !win.stats.growth,"lock clears data")
                    win.check(!win.find(bar.contentItem,"mouseBatteryLabel").visible,"mouse hidden while locked")
                    win.check(!win.find(battery, "batteryProfile").visible, "hide power mode in battery")
                    for (const panel of win.panels) win.verifyLayout(panel,true)
                    win.check(power.items.length === 1 && power.items[0].label === "lock","lock retained")
                    win.check(win.blocks(wifi).some(c => c.Layout.row === wifi.slot("list")), "networks with hidden status")
                    win.check(win.blocks(notifications).some(c => c.Layout.row === notifications.slot("list")),"rules with hidden count")
                    win.check(win.blocks(wallpaper).some(c => c.Layout.row === wallpaper.slot("gallery")), "gallery with hidden header")
                    WidgetPrefs.saveValues({panelContents:{},minimalBar:true,memoryTracking:false})
                    win.stats.history.locked = false
                    break
                case 4:
                    win.check(!win.stats.mouse.watching && !win.stats.watchMemory,"minimal and off")
                    for (const panel of win.panels) win.verifyLayout(panel,false)
                    console.log("Panel stacks OK")
                    Qt.quit()
                }
            }
        }
    }
}
