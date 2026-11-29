import QtQuick
import QtQuick.Layouts
import Quickshell

// Панель истории уведомлений + режим «не беспокоить».
ColumnLayout {
    id: root
    spacing: 8

    readonly property int rowHeight: 64
    readonly property int maxListHeight: 420
    readonly property real listH: Math.min(maxListHeight,
                                           Math.max(1, Notif.history.length) * rowHeight)

    // пока панель открыта, всё считается прочитанным
    Component.onCompleted: Notif.markAllRead()

    Connections {
        target: Notif
        function onHistoryChanged() {
            if (Ui.notifyOpen && Notif.unread > 0)
                Notif.markAllRead()
        }
    }

    // ---- шапка -----------------------------------------------------
    RowLayout {
        Layout.fillWidth: true
        spacing: 8

        Text {
            text: "NOTIFICATIONS // LOG"
            color: Theme.accent
            font.family: Theme.mono
            font.pixelSize: Theme.fontSize
            font.letterSpacing: 2
        }

        Item { Layout.fillWidth: true }

        Rectangle {
            implicitWidth: dndLabel.implicitWidth + 14
            implicitHeight: 20
            color: dndHover.hovered ? Theme.line : "transparent"
            border.width: 1
            border.color: Notif.dnd ? Theme.warn : Theme.line

            Text {
                id: dndLabel
                anchors.centerIn: parent
                text: Notif.dnd ? "dnd: on" : "dnd: off"
                color: Notif.dnd ? Theme.warn : Theme.muted
                font.family: Theme.mono
                font.pixelSize: Theme.fontSize - 1
            }

            TapHandler { onTapped: Notif.dnd = !Notif.dnd }
            HoverHandler { id: dndHover; cursorShape: Qt.PointingHandCursor }
        }
    }

    RowLayout {
        Layout.fillWidth: true
        spacing: 8

        Text {
            text: Notif.unread > 0 ? Notif.unread + " новых" : "все прочитаны"
            color: Notif.unread > 0 ? Theme.warn : Theme.dim
            font.family: Theme.mono
            font.pixelSize: Theme.fontSize - 1
        }

        Item { Layout.fillWidth: true }

        Text {
            text: Notif.history.length + " / " + Notif.historyMax
            color: Theme.dim
            font.family: Theme.mono
            font.pixelSize: Theme.fontSize - 1
        }
    }

    Rectangle { Layout.fillWidth: true; Layout.preferredHeight: 1; color: Theme.line }

    // ---- история ---------------------------------------------------
    ListView {
        id: list

        Layout.fillWidth: true
        Layout.preferredHeight: root.listH
        implicitHeight: root.listH
        visible: Notif.history.length > 0
        clip: true
        model: Notif.history
        boundsBehavior: Flickable.StopAtBounds

        delegate: Rectangle {
            id: row

            required property var modelData
            required property int index

            width: list.width
            height: root.rowHeight
            color: rowHover.hovered ? Qt.rgba(0.31, 0.64, 0.68, 0.08) : "transparent"

            Rectangle {
                anchors.left: parent.left
                anchors.top: parent.top
                anchors.bottom: parent.bottom
                width: 2
                color: row.modelData.urgency === 2 ? Theme.alert
                     : row.modelData.urgency === 0 ? Theme.dim
                     : Theme.accent
            }

            ColumnLayout {
                anchors.left: parent.left
                anchors.leftMargin: 10
                anchors.right: parent.right
                anchors.rightMargin: 6
                anchors.top: parent.top
                anchors.topMargin: 5
                spacing: 1

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 6

                    Text {
                        Layout.fillWidth: true
                        text: row.modelData.app
                        color: row.modelData.read ? Theme.muted : Theme.accent
                        elide: Text.ElideRight
                        font.family: Theme.mono
                        font.pixelSize: Theme.fontSize - 2
                        font.letterSpacing: 1
                    }

                    Text {
                        text: Notif.timeText(row.modelData.time)
                        color: Theme.dim
                        font.family: Theme.mono
                        font.pixelSize: Theme.fontSize - 2
                    }

                    Text {
                        text: "×"
                        color: rowCloseHover.hovered ? Theme.alert : Theme.dim
                        font.family: Theme.mono
                        font.pixelSize: Theme.fontSize + 1

                        TapHandler { onTapped: Notif.removeHistory(row.index) }
                        HoverHandler { id: rowCloseHover; cursorShape: Qt.PointingHandCursor }
                    }
                }

                Text {
                    Layout.fillWidth: true
                    text: row.modelData.summary
                    textFormat: Text.PlainText
                    elide: Text.ElideRight
                    color: Theme.fg
                    font.family: Theme.mono
                    font.pixelSize: Theme.fontSize - 1
                    font.bold: true
                }

                Text {
                    Layout.fillWidth: true
                    visible: text !== ""
                    text: row.modelData.body
                    textFormat: Text.PlainText
                    wrapMode: Text.Wrap
                    maximumLineCount: 2
                    elide: Text.ElideRight
                    color: Theme.muted
                    font.family: Theme.mono
                    font.pixelSize: Theme.fontSize - 2
                    lineHeight: 1.1
                }
            }

            HoverHandler { id: rowHover }
        }
    }

    Text {
        Layout.fillWidth: true
        Layout.preferredHeight: 48
        visible: Notif.history.length === 0
        text: "— уведомлений нет —"
        color: Theme.dim
        font.family: Theme.mono
        font.pixelSize: Theme.fontSize - 1
        horizontalAlignment: Text.AlignHCenter
        verticalAlignment: Text.AlignVCenter
    }

    Rectangle { Layout.fillWidth: true; Layout.preferredHeight: 1; color: Theme.line }

    // ---- подвал ----------------------------------------------------
    RowLayout {
        Layout.fillWidth: true
        spacing: 8

        Rectangle {
            implicitWidth: clearLabel.implicitWidth + 16
            implicitHeight: 22
            color: clearHover.hovered ? Theme.line : "transparent"
            border.width: 1
            border.color: Theme.line

            Text {
                id: clearLabel
                anchors.centerIn: parent
                text: "clear all"
                color: clearHover.hovered ? Theme.fg : Theme.muted
                font.family: Theme.mono
                font.pixelSize: Theme.fontSize - 1
            }

            TapHandler { onTapped: Notif.clearHistory() }
            HoverHandler { id: clearHover; cursorShape: Qt.PointingHandCursor }
        }

        Item { Layout.fillWidth: true }

        Text {
            text: "esc"
            color: Theme.dim
            font.family: Theme.mono
            font.pixelSize: Theme.fontSize - 2
        }
    }
}
