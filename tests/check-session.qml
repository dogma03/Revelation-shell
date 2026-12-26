import QtQuick
import QtTest
import Quickshell

// Started in a temporary home with a test dispatch receiver by test_desktop.py.
ShellRoot {
    id: suite
    property int step: 0
    property var writes: []
    function check(value, label) { if (!value) throw new Error(label) }
    SessionHistory {
        id: log
        onCommand: line => suite.writes.push(line)
    }
    TestEvent { id: mouse }
    FloatingWindow {
        implicitWidth: 1152
        implicitHeight: 732
        OverviewGrid {
            id: grid
            anchors.fill: parent
            screens: [{name:"eDP-1", width:1920,height:1200},{name:"HDMI-A-1",width:1920,height:1080}]
            feed: ({ready:true,failed:false,clients:[
                {id:42,output:"eDP-1",app:"editor",title:"A private document",tags:[1],focused:true},
                {id:82,output:"HDMI-A-1",app:"terminal",title:"Another title",tags:[2],focused:false}
            ]})
        }
    }
    function rules() {
        const batteryKey = Notif.rules.keyFor({appName:"Revelation Shell"})
        check(Notif.rules.modeFor(batteryKey) === "silent", "existing battery rule")
        check(Notif.rules.modeFor("name:another") === "history", "unrelated rule")
        check(!WidgetPrefs.activityTracking && !WidgetPrefs.batteryHistory && !WidgetPrefs.pingEnabled
              && !WidgetPrefs.edgeWave && !WidgetPrefs.customBorders && !WidgetPrefs.adaptivePalette
              && !WidgetPrefs.panelShade && !WidgetPrefs.presenting && !WidgetPrefs.systemScan,"defaults")
        check(WidgetPrefs.warmthAt(7.5) === 0.5 && WidgetPrefs.warmthAt(20) === 0.5,"transitions")
        check(WidgetPrefs.warmthAt(12) === 0 && WidgetPrefs.warmthAt(0) === 1,"daylight")
        check(IdlePause.start("15")==="ok" && IdlePause.active,"timed pause")
        IdlePause.now += 900001
        check(!IdlePause.active,"pause expiry")
        check(IdlePause.start("60")==="ok","new timer")
        const media = {bus:"example",track:0}
        const source = {dbusName:"example",uniqueId:0,isPlaying:true}
        check(IdlePause.matches(media,0,[],[source]),"playback")
        source.uniqueId = 1
        check(!IdlePause.matches(media,0,[],[source]),"track changed")
        source.uniqueId = 0
        source.isPlaying = false
        check(!IdlePause.matches(media,0,[],[source]),"paused player")
        check(IdlePause.matches({app:"app"},0,[{appId:"app"}],[]),"app window")
        check(!IdlePause.matches({app:"app"},0,[{appId:"other"}],[]),"app closed")
    }
    function presentation() {
        const fake = {
            appName:"test", summary:"Private notification", body:"Test body",
            hints:{"suppress-sound":true}, closed:{connect:() => {}},
            expire:function() { this.tracked = false }
        }
        Ui.toggleLauncher()
        Notif.handle(fake)
        Notif.setToastHovered(fake, "eDP-1", true)
        check(Notif.toasts.length === 1 && Notif.unread === 1 && Ui.launcherOpen,"open before presentation")
        WidgetPrefs.save("presenting",true)
        check(!Ui.launcherOpen && !Notif.toasts.length && !Notif.hoveredToasts.length && !fake.tracked,"dismiss existing toasts")
        Notif.handle(fake)
        check(!fake.tracked && !Notif.toasts.length && Notif.unread === 2,"no new toasts")
        Ui.toggleWifi()
        Ui.toggleBt()
        check(!Ui.wifiOpen && !Ui.btOpen,"no device panels")
        Ui.toggleNotify()
        check(Notif.unread === 2,"privacy notice keeps unread count")
        Ui.closeAll()
        WidgetPrefs.save("presenting",false)
        check(Notif.history.length === 2 && !Notif.toasts.length,"history preserved without replay")
        Ui.toggleNotify()
        check(!Notif.unread,"history marks messages read after presentation")
        Ui.closeAll()
        Notif.clearHistory()
    }
    function histories() {
        log.connected = true
        check(!writes.length,"no history without consent")
        WidgetPrefs.saveValues({activityTracking:true,batteryHistory:true,activity:1,topology:2,edgeWave:true,
            ioMap:4,artCover:3,events:1,nowPlaying:2,inbox:4})
        check(writes.includes("activity read") && writes.includes("battery read"),"read after enabling")
        log.receive("activity null")
        log.receive("battery null")
        const now = new Date().setHours(12,0,0,0)
        log.account(now,"editor")
        log.account(now+4000,"terminal")
        log.account(now+6000,"")
        check(log.apps.length === 2 && log.apps[0][1] === 4000 && log.apps[1][1] === 2000,"account focus")
        log.account(now+8000,"terminal")
        log.account(now+500000,"")
        check(log.apps[1][1] === 2000,"skip sleep")
        log.sample(now,80,6.7)
        log.sample(now+10000,80,6.8)
        log.sample(now+310000,79,6.9)
        log.sample(now+320000,-1,-1)
        check(log.battery.length === 2 && log.battery[0][3] === WidgetPrefs.powerMode,"battery sample cadence and mode")
        const time = Date.now()
        log.receive("battery "+JSON.stringify([[time-1000,73,4.1],[time-500,72,5.2,"eco"],[time-200,70,6.6,"other"]]))
        check(log.battery.length === 2 && log.battery[1][3] === "eco","legacy readings and known modes")
        WidgetPrefs.saveValues({healthHistory:true,stallLogging:true,stallThreshold:80})
        check(writes.includes("wear read") && writes.includes("stalls read"),"read health and stall logs")
        log.receive("wear null")
        log.receive("stalls null")
        log.sampleWear(now,98.3,14,4343,4435,"mAh")
        log.sampleWear(now+60000,96.9,14,4330,4435,"mAh")
        log.sampleWear(now+86400000,97,15,4302,4435,"mAh")
        check(log.wear.length === 2 && log.wear[0][3] === 4343 && log.wear[1][2] === 15,"one health sample per day")
        log.beat(time,48)
        log.beat(time+88,48)
        check(!log.measuredDelay,"ignore below threshold")
        log.beat(time+238,48)
        check(log.measuredDelay === 102,"excess wait")
        log.sampleLoad(time+239,47,69)
        check(log.stalls.length === 1 && log.stalls[0].join(",") === [time+239,102,47,69].join(","),"stall with load")
        log.lastBeat = time+2200
        log.mark("palette",time+2210)
        log.beat(time+2400,48)
        log.mark("calendar",time+2401)
        log.sampleLoad(time+2402,18,20)
        check(log.stalls[1][4] === "palette" && log.stalls[1][5] === 190,"match action before stall")
        log.receive("stalls "+JSON.stringify([[time-300,102,5,7],[time-100,110,20,10,"wifi",70],
            [time-70,80,2,3,"private title",50],[time-40,118,10,3,"wifi",-1]]))
        check(log.stalls.length === 2 && log.stalls[1][4] === "wifi","accept legacy and reject untrusted actions")
        log.beat(time+20000,48)
        check(!log.measuredDelay,"suspend ignored")
        log.locked = true
        check(!log.heartbeat.running,"stall monitor pauses at lock")
        log.locked = false
        check(log.clear("stalls") && !log.stalls.length && log.clear("wear") && !log.wear.length,"clear new data")
        log.receive("cleared stalls ok")
        log.receive("cleared wear ok")
        WidgetPrefs.saveValues({healthHistory:false,stallLogging:false})
        check(!log.heartbeat.running && !log.wearReady && !log.stallsReady,"monitor disabled")
        log.account(now+86400000,"")
        check(!log.apps.length,"midnight")
        check(log.clear("battery") && !log.battery.length,"clear battery history")
        check(log.clearStatus("battery") === "pending","wait for the disk acknowledgement")
        log.receive("battery " + JSON.stringify([[Date.now()-1000,90,7]]))
        check(!log.battery.length,"stale read while clearing")
        log.receive("cleared battery ok")
        check(log.clearStatus("battery") === "ok","confirmed removal")
        check(log.clear("activity") && log.clearStatus("activity") === "pending","clear app usage")
        log.receive("cleared activity failed")
        check(log.clearStatus("activity") === "failed" && log.ioError
              && writes[writes.length-1] === "activity read","read back after failed delete")
        check(!log.clear("missing") && log.clearStatus("missing") === "failed","unknown journal")
        WidgetPrefs.save("presenting",true)
        for (const key of ["activity","artCover","events","nowPlaying","topology","inbox"])
            check(!WidgetPrefs.enabled(key),"presentation " + key)
        check(WidgetPrefs.enabled("ioMap"),"non-personal widget")
        WidgetPrefs.save("presenting",false)
        check(WidgetPrefs.enabled("topology") && WidgetPrefs.edgeWave,"appearance restored")
        WidgetPrefs.save("minimalBar",true)
        check(!WidgetPrefs.edgeWave && !WidgetPrefs.enabled("ioMap"),"minimal desktop")
        WidgetPrefs.saveValues({minimalBar:false,powerMode:"eco"})
        check(!WidgetPrefs.edgeWave,"power saving")
        check(!JSON.stringify(writes).includes("private document"),"no titles in journals")
    }
    Timer {
        interval: 120
        repeat: true
        running: true
        onTriggered: {
            if (!WidgetPrefs.settingsLoaded) return
            try {
                switch (suite.step++) {
                    case 0:
                        suite.rules()
                        suite.presentation()
                        suite.histories()
                        WidgetPrefs.save("latency",1)
                        suite.check(!WidgetFeeds.pingTarget && !WidgetFeeds.pingClock.running,"visible without opt-in")
                        WidgetPrefs.save("pingEnabled",true)
                        suite.check(WidgetFeeds.pingClock.running && WidgetFeeds.pingClock.interval === 30000,"eco ping")
                        break
                    case 1:
                        suite.check(WidgetFeeds.pings.length === 1 && WidgetFeeds.pings[0] === 18.7,"latency sample")
                        WidgetPrefs.saveValues({powerMode:"balanced",pingHost:"9.9.9.9"})
                        suite.check(!WidgetFeeds.pings.length && WidgetFeeds.pingClock.interval === 5000,"host change")
                        suite.check(IdlePause.active,"new rule survives expiry cleanup")
                        IdlePause.start("stop")
                        suite.check(!IdlePause.active,"explicit stop")
                        mouse.mousePress(grid,60,106,Qt.LeftButton,0,1)
                        mouse.mouseMove(grid,86,130,10,Qt.LeftButton,0)
                        mouse.mouseMove(grid,grid.width-74,315,10,Qt.LeftButton,0)
                        suite.check(grid.dragged?.id === 42 && grid.target?.output === "HDMI-A-1"
                            && grid.target?.tag === 6,"drag across displays")
                        mouse.mouseRelease(grid,grid.width-74,315,Qt.LeftButton,0,1)
                        break
                    case 2:
                        suite.check(!grid.dragged && !grid.error,"successful drop")
                        suite.check(WidgetFeeds.pings.length === 1 && WidgetFeeds.pings[0] === -1
                            && !WidgetFeeds.pingError,"loss sample")
                        WidgetPrefs.save("latency",0)
                        suite.check(!WidgetFeeds.pingClock.running && !WidgetFeeds.pings.length
                            && !WidgetFeeds.pingTarget,"no hidden ping")
                        break
                    case 3:
                        console.log("Session checks passed")
                        Qt.quit()
                        break
                }
            } catch(e) {
                console.error(e,e.stack)
                Qt.quit()
            }
        }
    }
}
