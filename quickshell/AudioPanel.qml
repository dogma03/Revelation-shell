import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland

PanelWindow {
    id: panel
    property bool mixerOpen: false
    onVisibleChanged: if (!visible) mixerOpen = false
    screen: Ui.audioScreen || Ui.focusedScreen
    visible: Ui.audioOpen && screen === (Ui.audioScreen || Ui.focusedScreen)
    anchors { top: true; bottom: true; left: true; right: true }
    color: "transparent"
    exclusiveZone: 0
    focusable: true
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "kiroshi-audio"
    WlrLayershell.keyboardFocus: visible ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

    Item {
        anchors.fill: parent
        focus: true
        Keys.onEscapePressed: Ui.closeAll()
        MouseArea { anchors.fill: parent; onClicked: Ui.closeAll() }
        Rectangle {
            id: card
            anchors.right: parent.right
            anchors.rightMargin: 12
            anchors.top: Theme.barPosition === "top" ? parent.top : undefined
            anchors.bottom: Theme.barPosition === "bottom" ? parent.bottom : undefined
            anchors.margins: 8
            width: Math.min(400, panel.width - 16)
            height: body.implicitHeight + 24
            color: Theme.surface
            border.color: Theme.line
            MouseArea { anchors.fill: parent }
            ColumnLayout {
                id: body
                anchors { left: parent.left; right: parent.right; top: parent.top; margins: 12 }
                spacing: 6
                RowLayout {
                    Layout.fillWidth: true
                    Text {
                        Layout.fillWidth: true
                        text: panel.mixerOpen ? "Микшер приложений" : "Аудиовыход"
                        font.family: Theme.mono
                        color: Theme.accent
                    }
                    Text {
                        text: panel.mixerOpen ? "‹ К выходам" : "Приложения ›"
                        font.family: Theme.mono
                        color: Theme.fg
                        HoverHandler { cursorShape: Qt.PointingHandCursor }
                        TapHandler { onTapped: panel.mixerOpen = !panel.mixerOpen }
                    }
                }
                Loader {
                    Layout.fillWidth: true
                    visible: active
                    active: panel.visible && panel.mixerOpen
                    sourceComponent: AppMixer {
                        maxListHeight: Math.max(66, panel.height - 130)
                    }
                }
                ListView {
                    id: devices
                    visible: !panel.mixerOpen
                    Layout.fillWidth: true
                    Layout.preferredHeight: Math.min(count * 32, Math.max(32, panel.height - 140))
                    model: Sys.volume.outputs
                    clip: true
                    delegate: Rectangle {
                        required property var modelData
                        width: devices.width
                        height: 32
                        color: hover.hovered ? Theme.line : Theme.surface
                        Text {
                            anchors { fill: parent; margins: 4 }
                            verticalAlignment: Text.AlignVCenter
                            text: (modelData.selected ? "✓  " : "    ") + modelData.label
                            textFormat: Text.PlainText
                            elide: Text.ElideRight
                            font.family: Theme.mono
                            color: modelData.selected ? Theme.accent : Theme.fg
                        }
                        HoverHandler { id: hover; cursorShape: Qt.PointingHandCursor }
                        TapHandler { onTapped: Sys.volume.act(["select", modelData.sink, modelData.port]) }
                    }
                }
                Text {
                    visible: !panel.mixerOpen && !devices.count
                    text: "Нет доступных выходов"
                    color: Theme.muted
                    font.family: Theme.mono
                }
                Text {
                    visible: !panel.mixerOpen && Sys.volume.failed
                    text: "Не удалось изменить настройки звука"
                    color: Theme.warn
                    font.family: Theme.mono
                }
            }
        }
    }
}
