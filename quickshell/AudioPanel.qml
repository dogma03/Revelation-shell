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
            PanelStack {
                id: body
                anchors { left: parent.left; right: parent.right; top: parent.top; margins: 12 }
                panelKey: "audio"
                gap: 6
                RowLayout {
                    Layout.column: 0
                    Layout.row: body.slot("header")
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
                Rectangle { Layout.column: 0; Layout.row: body.slot("header", 1); Layout.fillWidth: true; implicitHeight: 1; color: Theme.line }
                RowLayout {
                    id: master
                    Layout.column: 0
                    Layout.row: body.slot("volume")
                    Layout.fillWidth: true
                    visible: body.shown("volume") && Sys.volume.pct >= 0
                    spacing: 4
                    Text {
                        Layout.fillWidth: true
                        text: WidgetPrefs.label("Громкость · ", "Volume · ") + Sys.volume.pct + "%"
                        color: Sys.volume.muted ? Theme.warn : Theme.fg
                        font.family: Theme.mono
                        font.pixelSize: Theme.fontSize
                        elide: Text.ElideRight
                        VolumeInput {
                            anchors.fill: parent
                            onAction: command => Sys.volume.act([command])
                            onOpenMenu: Sys.volume.act(["mute"])
                        }
                    }
                    Repeater {
                        model: ["down","up","mute"]
                        C.Button {
                            id: step
                            required property string modelData
                            text: modelData === "up" ? "+" : modelData === "down" ? "−"
                                : Sys.volume.muted ? WidgetPrefs.label("Включить","Unmute") : WidgetPrefs.label("Без звука","Mute")
                            Accessible.name: modelData === "up" ? WidgetPrefs.label("Громче","Louder")
                                : modelData === "down" ? WidgetPrefs.label("Тише","Quieter") : text
                            leftPadding: 10
                            rightPadding: 10
                            onClicked: Sys.volume.act([modelData])
                            contentItem: Text {
                                text: step.text
                                font.family: Theme.mono
                                font.pixelSize: Theme.fontSize
                                color: step.modelData === "mute" && Sys.volume.muted ? Theme.warn : Theme.fg
                            }
                            background: Rectangle {
                                color: step.hovered ? Theme.line : Theme.bg
                                border.color: step.visualFocus ? Theme.accent : Theme.line
                            }
                        }
                    }
                }
                Loader {
                    Layout.column: 0
                    Layout.row: body.slot("list")
                    Layout.fillWidth: true
                    visible: active
                    active: panel.visible && panel.mixerOpen
                    sourceComponent: AppMixer {
                        maxListHeight: Math.max(66, panel.height - 130 - (master.visible ? master.height + body.rowSpacing : 0))
                    }
                }
                ListView {
                    Layout.column: 0
                    Layout.row: body.slot("list", 1)
                    id: devices
                    visible: !panel.mixerOpen
                    Layout.fillWidth: true
                    Layout.preferredHeight: Math.min(count * 32, Math.max(32, panel.height - 140 - (master.visible ? master.height + body.rowSpacing : 0)))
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
                    Layout.column: 0
                    Layout.row: body.slot("list", 2)
                    visible: !panel.mixerOpen && !devices.count
                    text: WidgetPrefs.label("Нет доступных выходов", "No outputs available")
                    color: Theme.muted
                    font.family: Theme.mono
                }
                Text {
                    Layout.column: 0
                    Layout.row: body.slot("list", 3)
                    visible: !panel.mixerOpen && Sys.volume.failed
                    text: WidgetPrefs.label("Не удалось изменить настройки звука", "Could not change audio settings")
                    color: Theme.warn
                    font.family: Theme.mono
                }
            }
        }
    }
}
