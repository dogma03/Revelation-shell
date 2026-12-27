pragma ComponentBehavior: Bound
import QtQuick
import Quickshell

ShellRoot {
    FloatingWindow {
        id: previewWindow
        title: WidgetPrefs.label("Revelation · предпросмотр блокировки", "Revelation · lock screen preview")
        implicitWidth: 900
        implicitHeight: 540
        visible: true
        LockFace {
            id: face
            visible: !previewWindow.minimized
            anchors.fill: parent
            previewControls: controls
            awake: false
            onWakeRequested: awake = true
            accepting: true
            property string hint: WidgetPrefs.label("Предпросмотр · введи пробный текст", "Preview · enter sample text")
            prompt: hint
            onSubmitted: hint = WidgetPrefs.label("Демонстрация завершена", "Demo complete")
            Keys.onReleased: event => {
                if (awake && event.key === Qt.Key_Escape) {
                    event.accepted = true
                    awake = false
                }
            }
        }
        Rectangle {
            id: controls
            readonly property AsciiSaver saver: face.screensaver
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.bottom: parent.bottom
            anchors.bottomMargin: 16
            width: Math.min(parent.width - 16, caption.implicitWidth + 34)
            height: caption.implicitHeight + 16
            color: saver.color
            border.color: saver.accent
            visible: !face.awake
            opacity: hintTimer.running || saver.paused ? 0.95 : 0
            Behavior on opacity { NumberAnimation { duration: 180 } }
            Timer { id: hintTimer; interval: 3500; running: true }
            onVisibleChanged: if (visible) hintTimer.restart()
            Connections {
                target: controls.saver
                function onSelectionChanged() { hintTimer.restart() }
                function onPhotoActiveChanged() { hintTimer.restart() }
            }
            Text {
                id: caption
                anchors.centerIn: parent
                width: parent.width - 18
                textFormat: Text.PlainText
                font.family: face.terminalFont
                font.pixelSize: 13
                minimumPixelSize: 9
                fontSizeMode: Text.HorizontalFit
                horizontalAlignment: Text.AlignHCenter
                color: controls.saver.foreground
                text: {
                    const group = controls.saver.group
                    const info = controls.saver.eye || group
                    const label = WidgetPrefs.label(info.ru, info.name)
                    const position = (controls.saver.selection.index + 1) + "/" + group.scenes.length
                    const play = controls.saver.paused ? WidgetPrefs.label("продолжить", "resume") : WidgetPrefs.label("пауза", "pause")
                    const size = previewWindow.fullscreen ? WidgetPrefs.label("в окно", "windowed") : WidgetPrefs.label("на весь экран", "full screen")
                    if (controls.saver.photoActive)
                        return WidgetPrefs.label("Фото из символов    ← → галерея    Пробел ","Photo in glyphs    ← → gallery    Space ") + play
                            + "    F11 " + size + WidgetPrefs.label("    R сначала", "    R replay")
                    return label + "  " + position + WidgetPrefs.label("    ← → сцена    ↑ ↓ стиль    Пробел ", "    ← → scene    ↑ ↓ style    Space ") + play
                        + "    F11 " + size + WidgetPrefs.label("    R сначала", "    R replay")
                }
            }
            // The R key produces К with the Russian layout.
            function actionKey(event) {
                return event.key === "К".charCodeAt(0) || event.text.toLowerCase() === "к" ? Qt.Key_R : event.key
            }
            function navigates(key) {
                return [Qt.Key_Left, Qt.Key_Right, Qt.Key_Up, Qt.Key_Down, Qt.Key_Space, Qt.Key_R, Qt.Key_F11, Qt.Key_Escape].includes(key)
            }
            Keys.onPressed: event => {
                const key = actionKey(event)
                event.accepted = navigates(key)
                if (!event.accepted) return
                switch (key) {
                case Qt.Key_Left: saver.browse(0, -1); break
                case Qt.Key_Right: saver.browse(0, 1); break
                case Qt.Key_Up: saver.browse(-1, 0); break
                case Qt.Key_Down: saver.browse(1, 0); break
                case Qt.Key_Space: if (!event.isAutoRepeat) saver.paused = !saver.paused; break
                case Qt.Key_R:
                    if (!event.isAutoRepeat) saver.replay()
                    break
                case Qt.Key_F11: if (!event.isAutoRepeat) previewWindow.fullscreen = !previewWindow.fullscreen; break
                case Qt.Key_Escape: previewWindow.fullscreen = false; break
                }
                hintTimer.restart()
            }
            Keys.onReleased: event => { event.accepted = navigates(actionKey(event)) }
        }
    }
}
