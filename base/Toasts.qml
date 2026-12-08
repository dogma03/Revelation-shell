import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland
import Quickshell.Services.Notifications

// Одно окно уведомлений создаётся для каждого подключённого монитора.
Variants {
    model: Quickshell.screens
    delegate: PanelWindow {
    id: root
    required property var modelData
    readonly property bool expiryOwner: modelData === Quickshell.screens[0]

    visible: Notif.toasts.length > 0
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
                border.width: 1
                border.color: toastHover.hovered ? Theme.muted : Theme.line

                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: Notif.openSender(toast.n)
                }

                // цветная кромка по важности
                Rectangle {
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
                            visible: source !== ""
                            Layout.preferredWidth: 22
                            Layout.preferredHeight: 22
                            Layout.alignment: Qt.AlignVCenter
                            fillMode: Image.PreserveAspectFit
                            source: Notif.iconSource(toast.n)
                        }

                        Text {
                            Layout.fillWidth: true
                            text: Notif.appLabel(toast.n)
                            color: Theme.accent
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
                            text: "×"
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

                    Text {
                        Layout.fillWidth: true
                        visible: text !== ""
                        text: toast.n.summary
                        textFormat: Text.PlainText
                        wrapMode: Text.Wrap
                        maximumLineCount: 2
                        elide: Text.ElideRight
                        color: Theme.fg
                        font.family: Theme.mono
                        font.pixelSize: Theme.fontSize + 3
                        font.bold: true
                    }

                    Text {
                        Layout.fillWidth: true
                        visible: text !== ""
                        text: toast.n.body
                        textFormat: Text.PlainText
                        wrapMode: Text.Wrap
                        maximumLineCount: 4
                        elide: Text.ElideRight
                        color: Theme.muted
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
                                border.width: 1
                                border.color: Theme.line

                                Text {
                                    id: actionLabel
                                    anchors.centerIn: parent
                                    text: actionBtn.modelData.text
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
