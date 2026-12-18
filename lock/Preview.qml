pragma ComponentBehavior: Bound
import QtQuick
import Quickshell

ShellRoot {
    FloatingWindow {
        title: WidgetPrefs.label("Kiroshi · предпросмотр блокировки", "Kiroshi · lock screen preview")
        implicitWidth: 840
        implicitHeight: 560
        visible: true
        LockFace {
            anchors.fill: parent
            awake: false
            onWakeRequested: awake = true
            accepting: true
            property string hint: WidgetPrefs.label("Предпросмотр · введи пробный текст", "Preview · enter sample text")
            prompt: hint
            onSubmitted: hint = WidgetPrefs.label("Демонстрация завершена", "Demo complete")
        }
    }
}
