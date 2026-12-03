pragma ComponentBehavior: Bound
import QtQuick
import Quickshell

ShellRoot {
    FloatingWindow {
        title: "Kiroshi · предпросмотр блокировки"
        implicitWidth: 840
        implicitHeight: 560
        visible: true
        LockFace {
            anchors.fill: parent
            awake: false
            onWakeRequested: awake = true
            accepting: true
            property string hint: "Предпросмотр · введи пробный текст"
            prompt: hint
            onSubmitted: hint = "Демонстрация завершена"
        }
    }
}
