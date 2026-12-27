pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls.Basic as Controls
import QtQuick.Layouts
import Quickshell
import "DevicePolicy.js" as Policy

PanelStack {
    id: panel
    panelKey: "battery"
    gap: 7
    readonly property var stats: Sys.telemetry
    readonly property bool draining: stats.batteryState === "Discharging"

    component Label: Text {
        Layout.fillWidth: true
        elide: Text.ElideRight
        textFormat: Text.PlainText
        color: Theme.fg
        font.family: Theme.mono
        font.pixelSize: Theme.fontSize
    }
    Label { Layout.column: 0; Layout.row: panel.slot("charge"); text: WidgetPrefs.label("Батарея · ", "Battery · ") + (panel.stats.bat >= 0 ? panel.stats.bat + "%" : WidgetPrefs.label("нет данных", "No data")); color: Theme.accent }
    Controls.Button {
        id: profile
        objectName: "batteryProfile"
        Layout.column: 0
        Layout.row: panel.slot("profile")
        Layout.fillWidth: true
        visible: panel.shown("profile")
        leftPadding: 7
        rightPadding: 7
        text: WidgetPrefs.label("Режим · ", "Mode · ") + WidgetPrefs.powerNames[WidgetPrefs.powerMode] + "  ↗"
        contentItem: Label {
            text: profile.text
            color: WidgetPrefs.maximumSaving || profile.hovered ? Theme.accent : Theme.fg
            verticalAlignment: Text.AlignVCenter
        }
        background: Rectangle { color: profile.hovered || profile.visualFocus ? Theme.line : Theme.surface }
        onClicked: {
            const app = DesktopEntries.byId("kiroshi-control")
            const command = app?.command?.length ? Array.from(app.command) : ["kiroshi-control"]
            Ui.closeAll()
            Quickshell.execDetached(command.concat(["--section","performance"]))
        }
    }
    Label {
        Layout.column: 0
        Layout.row: panel.slot("rate")
        visible: panel.shown("rate")
        text: panel.stats.chargeRate > 0 ? WidgetPrefs.label("Зарядка · ","Charging · ")
                + panel.stats.batteryWatts.toLocaleString(WidgetPrefs.locale,"f",1)+WidgetPrefs.label(" Вт"," W")
            : panel.draining ? (panel.stats.batteryWatts >= 0
            ? WidgetPrefs.label("Расход: ", "Power draw: ") + panel.stats.batteryWatts.toLocaleString(WidgetPrefs.locale, 'f', 1) + WidgetPrefs.label(" Вт", " W")
            : WidgetPrefs.label("Расход неизвестен", "Power draw unknown"))
            : ({"Charging":WidgetPrefs.label("Идёт зарядка", "Charging"), "Full":WidgetPrefs.label("Полностью заряжена", "Fully charged"),
                "Not_charging":WidgetPrefs.label("Зарядка приостановлена", "Charging paused")})[panel.stats.batteryState] || WidgetPrefs.label("Состояние неизвестно", "Unknown state")
    }
    Label {
        Layout.column: 0
        Layout.row: panel.slot("time")
        readonly property int minutes: panel.stats.chargeMinutes
        visible: panel.shown("time") && (!panel.draining && panel.stats.bat >= 0 && (panel.stats.chargeLimit < 100 || panel.stats.batteryState === "Charging"))
        color: Theme.accent
        wrapMode: Text.Wrap
        elide: Text.ElideNone
        text: panel.stats.bat >= panel.stats.chargeLimit
            ? WidgetPrefs.label("Предел заряда достигнут · ","Charge target reached · ") + panel.stats.chargeLimit+"%"
            : minutes < 0 ? WidgetPrefs.label("Предел заряда · ","Charge target · ")+panel.stats.chargeLimit+"%"
            : WidgetPrefs.label("До ","To ")+panel.stats.chargeLimit+"%  ·  ≈ "
              +(minutes >= 60 ? Math.floor(minutes/60)+WidgetPrefs.label(" ч "," h ") : "")
              +minutes%60+WidgetPrefs.label(" мин"," min")
    }
    Label {
        Layout.column: 0
        Layout.row: panel.slot("time", 1)
        visible: panel.shown("time") && (panel.draining)
        readonly property int minutes: panel.stats.remainingMinutes
        text: minutes < 0 ? WidgetPrefs.label("Время работы неизвестно", "Runtime unknown")
            : minutes === 0 ? WidgetPrefs.label("Осталось менее минуты", "Less than a minute left")
            : WidgetPrefs.label("Осталось примерно ", "About ") + (minutes >= 60 ? Math.floor(minutes / 60) + WidgetPrefs.label(" ч ", " h ") : "") + minutes % 60 + WidgetPrefs.label(" мин", " min")
    }
    Label {
        Layout.column: 0
        Layout.row: panel.slot("forecast")
        readonly property var estimate: panel.draining ? Policy.forecast(panel.stats.lastPowerSample,
            WidgetPrefs.batteryTarget, panel.stats.remainingMinutes, panel.stats.bat) : null
        visible: panel.shown("forecast") && (!!estimate)
        color: Theme.accent
        wrapMode: Text.Wrap
        elide: Text.ElideNone
        text: {
            if (!estimate) return ""
            const when = (estimate.tomorrow ? WidgetPrefs.label("Завтра к ", "Tomorrow at ")
                : WidgetPrefs.label("К ", "At ")) + WidgetPrefs.batteryTarget
            if (estimate.left > 0) return when + " · ≈ " + estimate.percent + "%"
            if (estimate.left === 0) return when + WidgetPrefs.label(" · почти 0%", " · nearly 0%")
            const shortfall = -estimate.left
            return when + WidgetPrefs.label(" · не хватит ", " · short by ")
                + (shortfall >= 60 ? Math.floor(shortfall/60)+WidgetPrefs.label(" ч ", " h ") : "")
                + shortfall%60 + WidgetPrefs.label(" мин", " min")
        }
    }
    Label {
        Layout.column: 0
        Layout.row: panel.slot("health")
        visible: panel.shown("health") && (panel.stats.batteryHealth >= 0 || panel.stats.cycles >= 0)
        color: Theme.muted
        text: (panel.stats.batteryHealth >= 0 ? WidgetPrefs.label("Ёмкость ", "Health ")
              + panel.stats.batteryHealth.toLocaleString(WidgetPrefs.locale,'f',1) + "%"
              + WidgetPrefs.label("  Износ ","  Wear ") + Math.max(0,100-panel.stats.batteryHealth).toLocaleString(WidgetPrefs.locale,'f',1) + "%" : "")
            + (panel.stats.cycles >= 0 ? WidgetPrefs.label("  Циклы ", "  Cycles ") + panel.stats.cycles : "")
    }
    Label {
        Layout.column: 0
        Layout.row: panel.slot("capacity")
        visible: panel.shown("capacity") && (panel.stats.fullCapacity > 0 && panel.stats.designCapacity > 0)
        readonly property bool wh: panel.stats.capacityUnit === "Wh"
        text: WidgetPrefs.label("Полная / проектная    ","Full / design    ")
            + panel.stats.fullCapacity.toLocaleString(WidgetPrefs.locale,"f",wh ? 1 : 0)+" / "
            + panel.stats.designCapacity.toLocaleString(WidgetPrefs.locale,"f",wh ? 1 : 0)
            + (wh ? WidgetPrefs.label(" Вт·ч"," Wh") : WidgetPrefs.label(" мА·ч"," mAh"))
        color: Theme.muted
    }
    Loader {
        Layout.column: 0
        Layout.row: panel.slot("history")
        Layout.fillWidth: true
        active: panel.shown("history") && (WidgetPrefs.batteryHistory || WidgetPrefs.healthHistory)
        visible: panel.shown("history") && (active)
        sourceComponent: BatteryGraph { points: panel.stats.history.battery; wear: panel.stats.history.wear }
    }
}
