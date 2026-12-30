import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland
import Quickshell.Services.Notifications

// Одно окно уведомлений создаётся для каждого подключённого монитора.
Variants {
    model: Notif.toasts.length ? Quickshell.screens : []
    delegate: PanelWindow {
    id: root
    required property var modelData
    readonly property bool expiryOwner: modelData === Quickshell.screens[0]

    visible: !WidgetPrefs.presenting && Notif.toasts.length > 0
    screen: modelData
    color: "transparent"
    exclusiveZone: 0
    focusable: false

    anchors {
        top: Theme.barPosition === "top"
        bottom: Theme.barPosition === "bottom"
        right: true
    }
    margins {
        top: Theme.barPosition === "top" ? Math.max(0, Theme.barHeight - 10) : 0
        bottom: Theme.barPosition === "bottom" ? Theme.barHeight + 22 : 0
        right: 8
    }

    implicitWidth: Math.min(Theme.toastWidth, modelData.width - 16)
    implicitHeight: column.implicitHeight

    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "kiroshi-toasts-" + (modelData.name || "screen")
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

    function urgencyColor(u) {
        return u === NotificationUrgency.Critical ? Theme.alert
             : u === NotificationUrgency.Low ? Theme.dim
             : Theme.accent
    }

    Column {
        id: column
        width: parent.width
        spacing: 6

        Repeater {
            model: Notif.toasts

            delegate: Rectangle {
                id: toast

                required property var modelData
                readonly property var n: modelData.n

                width: column.width
                height: content.implicitHeight + 24
                color: Theme.surface
                border.width: WidgetPrefs.asciiNotifications ? 0 : 1
                border.color: toastHover.hovered ? Theme.muted : Theme.line
                AsciiFrame {
                    visible: WidgetPrefs.asciiNotifications
                    heavy: toast.n.urgency === NotificationUrgency.Critical
                    ink: heavy ? Theme.alert : toastHover.hovered ? Theme.fg : WidgetPrefs.asciiColor || Theme.accent
                }

                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: Notif.openSender(toast.n)
                }

                // цветная кромка по важности
                Rectangle {
                    visible: !WidgetPrefs.asciiNotifications
                    anchors.left: parent.left
                    anchors.top: parent.top
                    anchors.bottom: parent.bottom
                    width: 2
                    color: root.urgencyColor(toast.n.urgency)
                }

                ColumnLayout {
                    id: content
                    anchors.left: parent.left
                    anchors.leftMargin: 16
                    anchors.right: parent.right
                    anchors.rightMargin: 14
                    anchors.top: parent.top
                    anchors.topMargin: 12
                    spacing: 5

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 6

                        Image {
                            visible: !WidgetPrefs.asciiNotifications && source !== ""
                            Layout.preferredWidth: 22
                            Layout.preferredHeight: 22
                            Layout.alignment: Qt.AlignVCenter
                            fillMode: Image.PreserveAspectFit
                            source: WidgetPrefs.asciiNotifications ? "" : Notif.iconSource(toast.n)
                        }

                        Text {
                            Layout.fillWidth: true
                            text: WidgetPrefs.asciiNotifications ? "[ " + Notif.appLabel(toast.n) + " ]" : Notif.appLabel(toast.n)
                            textFormat: Text.PlainText
                            color: WidgetPrefs.asciiNotifications ? WidgetPrefs.asciiColor || Theme.accent : Theme.accent
                            elide: Text.ElideRight
                            font.family: Theme.mono
                            font.pixelSize: Theme.fontSize
                            font.letterSpacing: 1
                        }

                        Text {
                            text: Notif.timeText(toast.modelData.time)
                            color: Theme.dim
                            font.family: Theme.mono
                            font.pixelSize: Theme.fontSize
                        }

                        Text {
                            text: WidgetPrefs.asciiNotifications ? "[×]" : "×"
                            color: closeHover.hovered ? Theme.alert : Theme.dim
                            font.family: Theme.mono
                            font.pixelSize: Theme.fontSize + 2

                            MouseArea {
                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                onClicked: Notif.dismiss(toast.n)
                            }
                            HoverHandler { id: closeHover; cursorShape: Qt.PointingHandCursor }
                        }
                    }

                    AsciiDecode {
                        Layout.fillWidth: true
                        visible: text !== ""
                        text: toast.n.summary
                        critical: toast.n.urgency === NotificationUrgency.Critical
                        wrapMode: Text.Wrap
                        maximumLineCount: 2
                        elide: Text.ElideRight
                        ink: Theme.fg
                        font.family: Theme.mono
                        font.pixelSize: Theme.fontSize + 3
                        font.bold: true
                    }

                    AsciiDecode {
                        Layout.fillWidth: true
                        visible: text !== ""
                        text: toast.n.body
                        critical: toast.n.urgency === NotificationUrgency.Critical
                        wrapMode: Text.Wrap
                        maximumLineCount: 4
                        elide: Text.ElideRight
                        ink: Theme.muted
                        font.family: Theme.mono
                        font.pixelSize: Theme.fontSize + 1
                        lineHeight: 1.15
                    }

                    RowLayout {
                        Layout.fillWidth: true
                        Layout.topMargin: Notif.hasActions(toast.n) ? 3 : 0
                        spacing: 6
                        visible: Notif.hasActions(toast.n)

                        Repeater {
                            model: toast.n.actions

                            delegate: Rectangle {
                                id: actionBtn
                                required property var modelData

                                implicitWidth: actionLabel.implicitWidth + 14
                                implicitHeight: 26
                                color: actionHover.hovered ? Theme.line : "transparent"
                                border.width: WidgetPrefs.asciiNotifications ? 0 : 1
                                border.color: Theme.line

                                Text {
                                    id: actionLabel
                                    anchors.centerIn: parent
                                    text: WidgetPrefs.asciiNotifications ? "[ " + actionBtn.modelData.text + " ]" : actionBtn.modelData.text
                                    textFormat: Text.PlainText
                                    color: actionHover.hovered ? Theme.fg : Theme.muted
                                    font.family: Theme.mono
                                    font.pixelSize: Theme.fontSize
                                }

                                MouseArea {
                                    anchors.fill: parent
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: Notif.invoke(toast.n, actionBtn.modelData)
                                }
                                HoverHandler { id: actionHover; cursorShape: Qt.PointingHandCursor }
                            }
                        }

                        Item { Layout.fillWidth: true }
                    }
                }

                HoverHandler {
                    id: toastHover
                    onHoveredChanged: Notif.setToastHovered(toast.n, root.screen?.name || "", hovered)
                }

                Timer {
                    id: life
                    interval: Notif.timeoutMs(toast.n)
                    running: root.expiryOwner && interval > 0 && !Notif.isToastHovered(toast.n)
                    onTriggered: Notif.expire(toast.n)
                }
            }
        }
    }
    }
}
