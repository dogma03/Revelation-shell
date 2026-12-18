import QtQuick

Column {
    id: panel
    spacing: 7
    readonly property var stats: Sys.telemetry
    readonly property bool draining: stats.batteryState === "Discharging"

    component Label: Text {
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
}
