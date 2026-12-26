import QtQuick
import Quickshell
import Quickshell.Wayland

// Одно прозрачное окно на весь экран для всех попапов
// (система / календарь / питание). Клик мимо или Esc — закрыть.
PanelWindow {
    id: root

    readonly property bool anyOpen: Ui.sysOpen || Ui.calendarOpen || Ui.powerOpen
                                   || Ui.wallpaperOpen || Ui.notifyOpen
                                   || Ui.wifiOpen || Ui.btOpen || Ui.batteryOpen || Ui.captureOpen

    ActiveOutput {
        id: panelOutput
        requested: anyOpen && !Ui.panelOrigin && !(Ui.wallpaperOpen && Ui.wallpaperOrigin)
    }
    readonly property var panelScreen: Ui.wallpaperOpen
        ? (Ui.wallpaperOrigin || panelOutput.target)
        : (Ui.panelOrigin || panelOutput.target)
    readonly property bool interactivePanel: anyOpen && panelOutput.ready && !!panelScreen
    visible: card.present
    screen: card.shownScreen
    mask: interactivePanel ? null : emptyInput
    Region { id: emptyInput }
    focusable: interactivePanel && !Ui.sysOpen
    color: "transparent"
    exclusiveZone: 0

    anchors.top: true
    anchors.bottom: true
    anchors.left: true
    anchors.right: true

    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "kiroshi-panels"
    WlrLayershell.keyboardFocus: interactivePanel && !Ui.sysOpen ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

    Item {
        anchors.fill: parent
        focus: true

        Keys.onPressed: event => {
            if (event.key === Qt.Key_Escape) {
                Ui.closeAll()
                event.accepted = true
            }
        }

        PanelShade { progress: card.progress }
        // клик мимо карточки закрывает
        MouseArea {
            anchors.fill: parent
            onClicked: Ui.closeAll()
        }

        PanelEntrance {
            id: card
            effectInk: Theme.accent
            requested: root.interactivePanel && !!requestedPanel
            requestedScreen: root.panelScreen
            requestedPanel: Ui.sysOpen ? sysComponent
                          : Ui.wallpaperOpen ? wallpaperComponent
                          : Ui.notifyOpen ? (WidgetPrefs.presenting ? privateComponent : notifyComponent)
                          : Ui.wifiOpen ? wifiComponent
                          : Ui.captureOpen ? captureComponent
                          : Ui.batteryOpen ? batteryComponent
                          : Ui.btOpen ? btComponent
                          : Ui.calendarOpen ? calendarComponent
                          : Ui.powerOpen ? powerComponent : null

            anchors.top: Theme.barPosition === "top" ? parent.top : undefined
            anchors.bottom: Theme.barPosition === "bottom" ? parent.bottom : undefined
            anchors.right: parent.right
            anchors.topMargin: 6 + (WidgetPrefs.autoHideBar ? Theme.barHeight : 0)
            anchors.bottomMargin: anchors.topMargin
            anchors.rightMargin: 12

            width: card.shownPanel === sysComponent ? 440
                 : card.shownPanel === wallpaperComponent ? 620
                 : card.shownPanel === calendarComponent ? 320
                 : card.shownPanel === powerComponent ? (WidgetPrefs.asciiPower ? Math.min(382,root.width-24) : 240) : Theme.panelWidth
            height: loader.height + 28

            color: Theme.surface
            border.width: WidgetPrefs.asciiShell ? 0 : Theme.edgeWidth
            border.color: Theme.line
            radius: Theme.radius

            // поглощаем клики по карточке
            MouseArea { anchors.fill: parent }

            Rectangle {
                visible: !WidgetPrefs.asciiShell
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.top: parent.top
                height: 2
                color: Theme.accent
            }
            AsciiFrame { visible: WidgetPrefs.asciiShell }

            Loader {
                id: loader
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.top: parent.top
                anchors.leftMargin: 14
                anchors.rightMargin: 14
                anchors.topMargin: 14
                height: item ? item.implicitHeight : 0
                active: !WidgetPrefs.presenting || ![notifyComponent, wifiComponent, btComponent].includes(card.shownPanel)
                sourceComponent: card.shownPanel
            }
        }
    }

    Component { id: sysComponent; SysContent {} }
    Component { id: wallpaperComponent; WallpaperContent {} }
    Component {
        id: privateComponent
        Text {
            color: Theme.accent
            font.family: Theme.mono
            wrapMode: Text.Wrap
            text: WidgetPrefs.label("Демонстрация экрана · уведомления скрыты", "Presenting · notifications hidden")
        }
    }
    Component { id: notifyComponent; NotifyContent {} }
    Component { id: wifiComponent; WifiContent {} }
    Component { id: btComponent; BtContent {} }
    Component { id: calendarComponent; CalendarContent {} }
    Component { id: captureComponent; CaptureContent {} }
    Component { id: batteryComponent; BatteryContent {} }
    Component { id: powerComponent; PowerContent {} }
}
