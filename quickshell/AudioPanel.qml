import QtQuick
import QtQuick.Controls.Basic as C
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland

PanelWindow {
    id: panel
    property bool mixerPage: true
    readonly property bool mixerOpen: mixerPage && !WidgetPrefs.presenting
    onVisibleChanged: if (!visible) mixerPage = true
    onMixerOpenChanged: if (visible && Ui.audioOpen && card.effect === "ascii") card.replay()
    screen: card.shownScreen
    visible: card.present
    mask: Ui.audioOpen ? null : emptyInput
    Region { id: emptyInput }
    anchors { top: true; bottom: true; left: true; right: true }
    color: "transparent"
    exclusiveZone: 0
    focusable: Ui.audioOpen
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "kiroshi-audio"
    WlrLayershell.keyboardFocus: visible && Ui.audioOpen ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

    Item {
        anchors.fill: parent
        focus: true
        Keys.onEscapePressed: Ui.closeAll()
        PanelShade { progress: card.progress }
        MouseArea { anchors.fill: parent; onClicked: Ui.closeAll() }
        PanelEntrance {
            id: card
            requested: Ui.audioOpen && !!requestedScreen
            requestedScreen: Ui.audioScreen || Ui.focusedScreen
            effectInk: Theme.accent
            anchors.right: parent.right
            anchors.rightMargin: 12
            anchors.top: Theme.barPosition === "top" ? parent.top : undefined
            anchors.bottom: Theme.barPosition === "bottom" ? parent.bottom : undefined
            anchors.margins: 8
            anchors.topMargin: 8
            anchors.bottomMargin: anchors.topMargin
            width: Math.min(400, panel.width - 16)
            height: body.implicitHeight + 24
            color: Theme.surface
            border.color: Theme.line
            border.width: WidgetPrefs.asciiShell ? 0 : 1
            AsciiFrame { visible: WidgetPrefs.asciiShell }
            MouseArea { anchors.fill: parent }
            ColumnLayout {
                id: body
                anchors { left: parent.left; right: parent.right; top: parent.top; margins: 12 }
                spacing: 6
                RowLayout {
                    Layout.fillWidth: true
                    Text {
                        Layout.fillWidth: true
                        text: panel.mixerOpen ? WidgetPrefs.label("Микшер приложений", "App mixer") : WidgetPrefs.label("Аудиовыход", "Audio output")
                        font.family: Theme.mono
                        color: Theme.accent
                    }
                    C.Button {
                        id: switchPage
                        visible: !WidgetPrefs.presenting
                        text: panel.mixerOpen ? WidgetPrefs.label("Выходы ›", "Outputs ›") : WidgetPrefs.label("‹ Микшер", "‹ Mixer")
                        leftPadding: 9
                        rightPadding: 9
                        onClicked: panel.mixerPage = !panel.mixerPage
                        contentItem: Text { text: switchPage.text; font.family: Theme.mono; color: Theme.fg; font.pixelSize: Theme.fontSize }
                        background: Rectangle {
                            color: switchPage.hovered ? Theme.line : Theme.bg
                            border.color: switchPage.visualFocus ? Theme.accent : Theme.line
                        }
                    }
                }
                Rectangle { Layout.fillWidth: true; implicitHeight: 1; color: Theme.line }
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
                    model: panel.visible && !panel.mixerOpen ? Sys.volume.outputs : []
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
                    text: WidgetPrefs.label("Нет доступных выходов", "No outputs available")
                    color: Theme.muted
                    font.family: Theme.mono
                }
                Text {
                    visible: !panel.mixerOpen && Sys.volume.failed
                    text: WidgetPrefs.label("Не удалось изменить настройки звука", "Could not change audio settings")
                    color: Theme.warn
                    font.family: Theme.mono
                }
            }
        }
    }
}
