import QtQuick
import Quickshell
import "WindowOps.js" as Ops

ShellRoot {
    id: test
    property int warnings: 0
    property int queries: 0
    property int samples: 0
    DeviceHeat {
        id: heat
        connected: true
        onWarning: test.warnings++
        onRequested: test.queries++
    }
    PowerTrial {
        id: trial
        connected: true
        onRequestSample: test.samples++
    }
    function check(value, what) { if (!value) throw new Error(what) }
    function sample(c,t) { heat.receive([{id:"chip",kind:"gpu",label:"fake",c}],t) }
    function exercise() {
        check(!heat.enabled && !queries,"no background sampling")
        check(JSON.parse(heat.snapshot(10000)).pending && queries === 1,"on demand")
        sample(91,10001)
        check(!heat.devices[0].points.length && !warnings,"monitoring off")
        WidgetPrefs.save("thermalMonitoring",true)
        sample(84,20000)
        sample(85,35000)
        sample(90,50000)
        check(warnings === 1 && heat.devices[0].points.length === 3,"threshold")
        sample(79,65000)
        sample(88,80000)
        check(warnings === 1,"cooldown")
        sample(89,650000)
        check(warnings === 2,"rearmed after cooling")
        sample(88,1500000)
        check(warnings === 2,"hot latch")
        sample(80,1510000)
        sample(85,1530000)
        check(warnings === 3,"rearmed")
        for (let i=0;i<200;i++) sample(60,1550000+i*15000)
        check(heat.devices[0].points.length === 121,"bounded half-hour")
        WidgetPrefs.save("thermalMonitoring",false)
        check(!heat.devices.length && !Object.keys(heat.alarms).length,"temperature history cleared")

        trial.command("startA60",70,true,10000)
        check(!trial.count && samples === 1 && trial.running === "A","needs fresh sample")
        for (let i=0;i<=10;i++) trial.measure(10000+i*6500,5+i*0.65,true)
        check(!trial.running && Math.abs(trial.a.watts-8) < 0.00001,"time weighted power")
        WidgetPrefs.save("minimalBar",true)
        trial.command("startB",0,false,101000)
        trial.measure(101000,0,false)
        check(!trial.running && trial.error === "battery" && !trial.b && !!trial.a,"cannot test on AC")
        trial.command("startB",6,true,102000)
        for (let i=0;i<=12;i++) trial.measure(102000+i*5000,6,true)
        check(trial.b.seconds === 60 && trial.b.watts === 6 && !trial.a.settings.minimal && trial.b.settings.minimal,"B matches duration")
        trial.command("startA300",8,true,200000)
        trial.measure(200000,8,true)
        trial.measure(216000,8,true)
        check(!trial.running && trial.error === "gap" && !!trial.b,"reject suspend and keep old pair")
        trial.command("startA180",7,true,220000)
        trial.measure(220000,7,true)
        WidgetPrefs.save("powerMode","eco")
        trial.measure(225000,7,true)
        check(trial.error === "changed" && !trial.running,"abort on settings change")
        trial.command("startA180",7,true,230000)
        trial.locked = true
        check(trial.error === "locked" && !trial.running,"abort on lock")
        trial.command("clear",0,false)
        check(!trial.a && !trial.b && !trial.error,"reset")

        const left = {pid:42,app:"chat",title:"private"}
        const right = {pid:42,app:"chat",visible:false}
        let state = Ops.observeApps(null,[left,right],1)
        state = Ops.observeApps(state,[right],1000)
        check(!state.closed.length && !JSON.stringify(state).includes("private"),"other windows and privacy")
        state = Ops.observeApps(state,[],2000)
        check(state.closed.length === 1 && state.closed[0].at === 2000,"last window")
        check(!Ops.observeApps(state,[],21602000).closed.length,"expire")
        check(!Ops.observeApps(state,[left],3000).closed.length,"reopened")
        console.log("Power and temperature checks passed")
    }
    Timer {
        running: true
        interval: 130
        onTriggered: {
            try { test.exercise() } finally { Qt.quit() }
        }
    }
}
