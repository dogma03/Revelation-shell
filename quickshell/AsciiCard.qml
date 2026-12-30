pragma ComponentBehavior: Bound
import QtQuick
import "AsciiArt.js" as Art

Item {
    id: card
    required property string kind
    implicitWidth: 228
    implicitHeight: 98
    readonly property bool cover: kind === "artCover"
    readonly property bool weather: kind === "artWeather"
    readonly property bool wave: kind === "artSpectrum"
    readonly property color ink: WidgetPrefs.asciiColor || Theme.accent
    readonly property var observation: weather ? WidgetFeeds.weather : null
    readonly property string message: {
        if (weather) {
            if (!WidgetPrefs.weatherCity) return WidgetPrefs.label("Укажи город в", "Set a city in")
                + "\nLife Vision Revelation Control\n→ " + WidgetPrefs.label("Рабочий стол", "Desktop")
            if (!observation) return WidgetPrefs.label("Получаю погоду…", "Getting weather…")
            if (observation.error === "city") return WidgetPrefs.label("Город не найден", "City not found")
            if (observation.error) return WidgetPrefs.label("Нет данных о погоде", "Weather unavailable")
        }
        if (wave) {
            if (WidgetPrefs.savingPower) return WidgetPrefs.label("Энергосбережение", "Power saving")
            if (!WidgetFeeds.wavePlaying) return WidgetPrefs.label("Нет воспроизведения", "Nothing playing")
            if (!WidgetFeeds.levels.length) return WidgetPrefs.label("Ожидание звука · cava", "Waiting for audio · cava")
        }
        return ""
    }

    component Caption: Text {
        textFormat: Text.PlainText
        elide: Text.ElideRight
        font.family: WidgetPrefs.asciiFont
        color: Theme.fg
        font.pixelSize: 12
    }
    AsciiCanvas {
        visible: !card.cover && !card.message
        width: card.weather ? 108 : card.width
        height: card.height
        kind: card.kind
        accent: card.ink
        foreground: Theme.fg
        moving: !WidgetPrefs.sessionLocked
        levels: card.wave ? WidgetFeeds.levels : []
        uptime: card.kind === "artTree" ? Sys.telemetry.uptime : 0
        weatherCode: card.observation?.code ?? 0
        day: card.observation?.day ?? true
    }
    Loader {
        active: card.cover
        sourceComponent: AsciiCover {
            width: 98
            height: 98
            url: Sys.media.player?.trackArtUrl || ""
        }
    }
    Column {
        visible: card.cover
        anchors.verticalCenter: parent.verticalCenter
        x: 108
        width: card.width-x
        spacing: 5
        Caption { width: parent.width; text: card.cover ? Sys.media.title || WidgetPrefs.label("Нет трека","No track") : ""; wrapMode: Text.Wrap; maximumLineCount: 2; font.bold: true }
        Caption { width: parent.width; text: card.cover ? Sys.media.artist : ""; color: card.ink }
        Caption { visible: card.cover && Sys.media.active; text: Sys.media.playing ? "► ━━━━━" : "Ⅱ ┄┄┄┄┄"; color: Theme.muted }
    }
    Column {
        visible: card.weather && !card.message
        anchors.verticalCenter: parent.verticalCenter
        x: 112
        width: card.width-x
        spacing: 2
        Caption { width: parent.width; text: card.observation?.place || "" }
        Caption { text: (card.observation?.temperature ?? "—") + "°C"; font.pixelSize: 23; color: card.ink }
        Caption {
            width: parent.width
            text: {
                if (!card.observation || card.observation.error) return ""
                const condition = Art.condition(card.observation.code)
                const names = {clear:["Ясно","Clear"], partly:["Малооблачно","Partly cloudy"],
                    clouds:["Облачно","Cloudy"], fog:["Туман","Fog"], storm:["Гроза","Thunderstorm"],
                    snow:["Снег","Snow"], rain:["Дождь","Rain"]}
                return WidgetPrefs.label(names[condition][0], names[condition][1])
            }
        }
        Caption { text: "Open-Meteo"; font.pixelSize: 10; color: Theme.muted }
    }
    Caption {
        visible: !!text
        anchors.centerIn: parent
        width: card.width - 12
        horizontalAlignment: Text.AlignHCenter
        wrapMode: Text.Wrap
        color: Theme.muted
        text: card.message
    }
}
