import QtQuick

Column {
    id: panel
    spacing: 7
    readonly property var stats: Sys.telemetry
    readonly property bool draining: stats.batteryState === "Discharging"

    component Label: Text {
        width: panel.width
        elide: Text.ElideRight
        textFormat: Text.PlainText
        color: Theme.fg
        font.family: Theme.mono
        font.pixelSize: Theme.fontSize
    }
    Label { text: WidgetPrefs.label("Батарея · ", "Battery · ") + (panel.stats.bat >= 0 ? panel.stats.bat + "%" : WidgetPrefs.label("нет данных", "No data")); color: Theme.accent }
    Label {
        text: panel.draining ? (panel.stats.batteryWatts >= 0
            ? WidgetPrefs.label("Расход: ", "Power draw: ") + panel.stats.batteryWatts.toLocaleString(WidgetPrefs.locale, 'f', 1) + WidgetPrefs.label(" Вт", " W")
            : WidgetPrefs.label("Расход неизвестен", "Power draw unknown"))
            : ({"Charging":WidgetPrefs.label("Идёт зарядка", "Charging"), "Full":WidgetPrefs.label("Полностью заряжена", "Fully charged"),
                "Not_charging":WidgetPrefs.label("Зарядка приостановлена", "Charging paused")})[panel.stats.batteryState] || WidgetPrefs.label("Состояние неизвестно", "Unknown state")
    }
    Label {
        visible: panel.draining
        readonly property int minutes: panel.stats.remainingMinutes
        text: minutes < 0 ? WidgetPrefs.label("Время работы неизвестно", "Runtime unknown")
            : minutes === 0 ? WidgetPrefs.label("Осталось менее минуты", "Less than a minute left")
            : WidgetPrefs.label("Осталось примерно ", "About ") + (minutes >= 60 ? Math.floor(minutes / 60) + WidgetPrefs.label(" ч ", " h ") : "") + minutes % 60 + WidgetPrefs.label(" мин", " min")
    }
    Label {
        visible: panel.stats.batteryHealth >= 0 || panel.stats.cycles >= 0
        color: Theme.muted
        text: (panel.stats.batteryHealth >= 0 ? WidgetPrefs.label("Ёмкость ", "Health ")
              + panel.stats.batteryHealth.toLocaleString(WidgetPrefs.locale,'f',1) + "%"
              + WidgetPrefs.label("  Износ ","  Wear ") + Math.max(0,100-panel.stats.batteryHealth).toLocaleString(WidgetPrefs.locale,'f',1) + "%" : "")
            + (panel.stats.cycles >= 0 ? WidgetPrefs.label("  Циклы ", "  Cycles ") + panel.stats.cycles : "")
    }
    Label {
        visible: panel.stats.fullCapacity > 0 && panel.stats.designCapacity > 0
        readonly property bool wh: panel.stats.capacityUnit === "Wh"
        text: WidgetPrefs.label("Полная / проектная    ","Full / design    ")
            + panel.stats.fullCapacity.toLocaleString(WidgetPrefs.locale,"f",wh ? 1 : 0)+" / "
            + panel.stats.designCapacity.toLocaleString(WidgetPrefs.locale,"f",wh ? 1 : 0)
            + (wh ? WidgetPrefs.label(" Вт·ч"," Wh") : WidgetPrefs.label(" мА·ч"," mAh"))
        color: Theme.muted
    }
    Loader {
        width: parent.width
        active: WidgetPrefs.batteryHistory || WidgetPrefs.healthHistory
        visible: active
        sourceComponent: BatteryGraph { points: panel.stats.history.battery; wear: panel.stats.history.wear }
    }
}
