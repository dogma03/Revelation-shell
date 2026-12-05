pragma Singleton
import QtQuick

// Синглтоны тяжёлых источников данных: один на всю оболочку,
// чтобы на двух мониторах не запускалось по два опроса.
QtObject {
    readonly property Telemetry telemetry: Telemetry {}
    readonly property Volume volume: Volume {}
    readonly property Media media: Media {}
}
