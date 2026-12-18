import QtQuick
import Quickshell
import Quickshell.Wayland

// Одно прозрачное окно на весь экран для всех попапов
// (система / календарь / питание). Клик мимо или Esc — закрыть.
PanelWindow {
    id: root

    readonly property bool anyOpen: Ui.sysOpen || Ui.calendarOpen || Ui.powerOpen
                                   || Ui.wallpaperOpen || Ui.notifyOpen
                                   || Ui.wifiOpen || Ui.btOpen || Ui.batteryOpen

    ActiveOutput {
        id: panelOutput
        requested: anyOpen && !Ui.panelOrigin && !(Ui.wallpaperOpen && Ui.wallpaperOrigin)
    }
    readonly property var panelScreen: Ui.wallpaperOpen
        ? (Ui.wallpaperOrigin || panelOutput.target)
        : (Ui.panelOrigin || panelOutput.target)
    readonly property bool interactivePanel: anyOpen && panelOutput.ready && !!panelScreen
    visible: !!motion.shownPanel && !!motion.shownScreen
    screen: motion.shownScreen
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

        // клик мимо карточки закрывает
        MouseArea {
            anchors.fill: parent
            onClicked: Ui.closeAll()
        }

        Rectangle {
            id: card
            transform: PanelEntrance {
                id: motion
                requestedScreen: root.interactivePanel ? root.panelScreen : null
                requestedPanel: Ui.sysOpen ? sysComponent
                              : Ui.wallpaperOpen ? wallpaperComponent
                              : Ui.notifyOpen ? notifyComponent
                              : Ui.wifiOpen ? wifiComponent
                              : Ui.batteryOpen ? batteryComponent
                              : Ui.btOpen ? btComponent
                              : Ui.calendarOpen ? calendarComponent
                              : Ui.powerOpen ? powerComponent : null
            }

            anchors.top: Theme.barPosition === "top" ? parent.top : undefined
            anchors.bottom: Theme.barPosition === "bottom" ? parent.bottom : undefined
            anchors.right: parent.right
            anchors.topMargin: 6 + (WidgetPrefs.autoHideBar ? Theme.barHeight : 0)
            anchors.bottomMargin: anchors.topMargin
            anchors.rightMargin: 12

            width: motion.shownPanel === sysComponent ? 440
                 : motion.shownPanel === wallpaperComponent ? 620
                 : motion.shownPanel === calendarComponent ? 320
                 : motion.shownPanel === powerComponent ? 240 : Theme.panelWidth
            height: loader.height + 28

            color: Theme.surface
            border.width: Theme.edgeWidth
            border.color: Theme.line
            radius: Theme.radius

            // поглощаем клики по карточке
            MouseArea { anchors.fill: parent }

            Rectangle {
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.top: parent.top
                height: 2
                color: Theme.accent
            }

            Loader {
                id: loader
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.top: parent.top
                anchors.leftMargin: 14
                anchors.rightMargin: 14
                anchors.topMargin: 14
                height: item ? item.implicitHeight : 0
                sourceComponent: motion.shownPanel
            }
        }
    }

    Component { id: sysComponent; SysContent {} }
    Component { id: wallpaperComponent; WallpaperContent {} }
    Component { id: notifyComponent; NotifyContent {} }
    Component { id: wifiComponent; WifiContent {} }
    Component { id: btComponent; BtContent {} }
    Component { id: calendarComponent; CalendarContent {} }
    Component { id: batteryComponent; BatteryContent {} }
    Component { id: powerComponent; PowerContent {} }
}
