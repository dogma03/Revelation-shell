// Instantiated alongside the actual windows in the private offscreen harness.
import QtQuick
import Quickshell

Timer {
    id: check
    required property var launch
    required property var panelHost
    required property var audioHost
    readonly property var stats: Sys.telemetry
    readonly property var screen: Quickshell.screens[0]
    property int step: 0
    property int changes: 0
    property double galleryDeadline: 0
    property var retainedPanel
    property var retainedRam
    property var retainedIcon
    function tags(active) {
        return [{name: screen.name, tags: [{id:1, active, apps:["app-0003"], windows:["App"]}]}]
    }
    property Connections observe: Connections {
        target: WidgetPrefs
        function onValuesChanged() { ++check.changes }
    }
    function verify(value, label) { if (!value) { Qt.quit(); throw new Error(label) } }
    interval: 200
    repeat: true
    running: true
    onTriggered: {
        switch (step++) {
        case 0:
            verify(Ui.barsReady() && !panelHost.active && !audioHost.active, "startup")
            verify(!Wallpaper.lister.running && !launch.apps.length, "no hidden list")
            verify(stats.sampleRequest === "sample basic packets disk net temps", "default requests")
            verify(!!Ui.ramCard, "desktop ready")
            retainedRam = Ui.ramCard
            MangoTags.outputs = tags(true)
            stats.sample()
            Ui.toggleLauncher()
            break
        case 1:
            verify(Ui.tagIcon?.modelData === "app-0003", "bar icon created")
            retainedIcon = Ui.tagIcon
            MangoTags.outputs = tags(false)
            WidgetPrefs.save("language", "en")
            verify(launch.visible && launch.apps.length === 32, "show applications")
            launch.testText = "application 0003"
            verify(launch.selection?.name === "Application 0003", "app ranking")
            launch.testText = "settings wallpaper"
            verify(launch.selection?.actionKey === "wallpaper", "settings search")
            Ui.closeAll()
            break
        case 2:
            verify(Ui.ramCard === retainedRam && Ui.ramCard.caption === "Memory", "translate in place")
            verify(Ui.tagIcon === retainedIcon && !!Ui.tagIcon, "keep icon on focus change")
            verify(!launch.visible && !launch.apps.length && !launch.matches.length, "release app list")
            verify(WidgetFeeds.disks.length && WidgetFeeds.traffic.length, "collect active feeds")
            verify(stats.processes.length && stats.cpuHistory.length, "active sample")
            stats.history.locked = true
            verify(stats.sampleRequest === "sample basic" && !stats.taskClock.running, "lock")
            verify(!WidgetFeeds.disks.length && !WidgetFeeds.traffic.length && !WidgetFeeds.waveEnabled, "lock feeds")
            stats.sample()
            break
        case 3:
            stats.history.locked = false
            verify(stats.showTasks && stats.sampleRequest.includes("disk"), "resume")
            WidgetPrefs.coveredOutputs = [screen.name]
            verify(stats.sampleRequest === "sample basic" && !stats.showTasks, "covered")
            WidgetPrefs.coveredOutputs = []
            changes = 0
            WidgetPrefs.saveValues({disk:0,ioMap:0,packets:0,heat:0,cpu:0,processes:0})
            verify(stats.sampleRequest === "sample basic net", "network only")
            stats.sample()
            break
        case 4:
            WidgetPrefs.storage.reload()
            verify(changes === 1, "single update for a saved settings change")
            WidgetPrefs.save("radar",4)
            changes = 0
            WidgetPrefs.save("radar",4)
            WidgetPrefs.storage.reload()
            break
        case 5:
            verify(changes === 0, "skip identical settings")
            WidgetPrefs.save("minimalBar",true)
            verify(!MangoTags.watching && stats.sampleRequest === "sample basic", "minimal")
            WidgetPrefs.save("minimalBar",false)
            verify(MangoTags.watching && stats.sampleRequest === "sample basic net", "return from minimal")
            Ui.toggleCalendar(screen)
            break
        case 6:
            verify(panelHost.item?.visible && panelHost.retained, "calendar")
            retainedPanel = panelHost.item
            Ui.closeAll()
            verify(panelHost.active, "closing animation")
            interval = 40
            break
        case 7:
            Ui.toggleNotify(screen)
            interval = 220
            break
        case 8:
            verify(panelHost.item === retainedPanel && panelHost.item.visible, "reopen while closing")
            Ui.closeAll()
            break
        case 9:
            verify(!panelHost.active, "release calendar")
            Ui.toggleAudio(screen)
            break
        case 10:
            verify(audioHost.item?.visible, "mixer")
            Ui.closeAll()
            break
        case 11:
            verify(!audioHost.active, "release mixer")
            Wallpaper.releaseGallery.interval = 370
            Ui.toggleWallpaper(screen)
            break
        case 12:
            verify(Wallpaper.ready && !!Wallpaper.previews?.["/sample.png"], "visible thumbnail")
            Ui.closeAll()
            break
        case 13:
            Ui.toggleWallpaper(screen)
            break
        case 14:
            verify(Wallpaper.lister.running && Wallpaper.ready, "reuse on quick reopen")
            Ui.closeAll()
            // The release timer and the worker's exit are separate events.
            // Allow the child to report its exit after the cache is dropped.
            galleryDeadline = Date.now() + 1500
            interval = 60
            break
        case 15:
            if ((Wallpaper.releaseGallery.running || Wallpaper.lister.running) && Date.now() < galleryDeadline) {
                step--
                return
            }
            verify(!Wallpaper.lister.running && !Wallpaper.ready && !Wallpaper.files.length, "release gallery")
            Wallpaper.random()
            interval = 510
            break
        case 16:
            verify(Wallpaper.current === "/other.png" && !Wallpaper.lister.running, "one-shot random")
            interval = 200
            WidgetPrefs.save("panelAnimations", false)
            Ui.toggleSys(screen)
            break
        case 17:
            const rows = panelHost.item?.testBody?.processRows || []
            verify(rows.length === 8 && rows[0].name === "example 1" && rows[7].name === "example 8", "system rows")
            Ui.toggleWifi(screen)
            break
        case 18:
            verify(Net.panelOpen && !!panelHost.item?.testBody, "Wi-Fi")
            Ui.toggleBt(screen)
            break
        case 19:
            verify(!Net.panelOpen && Bt.panelOpen && !!panelHost.item?.testBody, "Bluetooth")
            Ui.togglePower(screen)
            break
        case 20:
            verify(!Bt.panelOpen && !!panelHost.item?.testBody?.items?.length, "power")
            Ui.toggleBattery(screen)
            break
        case 21:
            verify(Ui.batteryOpen && !!panelHost.item?.testBody, "battery")
            Ui.toggleCapture(screen)
            break
        case 22:
            verify(Ui.captureOpen && !!panelHost.item?.testBody, "capture")
            Ui.closeAll()
            verify(!Ui.toastWindow, "no empty toast window")
            Notif.toasts = [{time: Date.now(), n: {appName:"Test", summary:"Hello", body:"Example",
                actions:[], urgency:1, expireTimeout:0}}]
            break
        case 23:
            verify(!panelHost.active && Ui.toastWindow?.visible, "release panels, deliver toast")
            Notif.expire(Notif.toasts[0].n)
            break
        case 24:
            verify(!Ui.toastWindow, "release last toast window")
            verify(Ui.barsReady(), "bar still available")
            console.log("Shell efficiency checks passed")
            Qt.quit()
        }
    }
}
