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
    Label { text: "Батарея · " + (panel.stats.bat >= 0 ? panel.stats.bat + "%" : "нет данных"); color: Theme.accent }
    Label {
        text: panel.draining ? (panel.stats.batteryWatts >= 0
            ? "Расход: " + panel.stats.batteryWatts.toLocaleString(Qt.locale(), 'f', 1) + " Вт"
            : "Расход неизвестен")
            : ({"Charging":"Идёт зарядка", "Full":"Полностью заряжена",
                "Not_charging":"Зарядка приостановлена"})[panel.stats.batteryState] || "Состояние неизвестно"
    }
    Label {
        visible: panel.draining
        readonly property int minutes: panel.stats.remainingMinutes
        text: minutes < 0 ? "Время работы неизвестно"
            : minutes === 0 ? "Осталось менее минуты"
            : "Осталось примерно " + (minutes >= 60 ? Math.floor(minutes / 60) + " ч " : "") + minutes % 60 + " мин"
    }
}
