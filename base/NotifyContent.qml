import QtQuick
import QtQuick.Layouts
import Quickshell

// Панель истории уведомлений + режим «не беспокоить».
PanelStack {
    id: root
    panelKey: "notifications"
    gap: 8

    property string editingKey: ""
    property string editingName: ""
    readonly property int rowHeight: WidgetPrefs.asciiNotifications ? 78 : 64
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
        Layout.column: 0
        Layout.row: root.slot("header")
        visible: root.shown("header")
        Layout.fillWidth: true
        spacing: 8

        Text {
            text: WidgetPrefs.label("УВЕДОМЛЕНИЯ // ЖУРНАЛ", "NOTIFICATIONS // LOG")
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
                text: Notif.dnd ? WidgetPrefs.label("не беспокоить: вкл", "dnd: on") : WidgetPrefs.label("не беспокоить: выкл", "dnd: off")
                color: Notif.dnd ? Theme.warn : Theme.muted
                font.family: Theme.mono
                font.pixelSize: Theme.fontSize - 1
            }

            TapHandler { onTapped: Notif.dnd = !Notif.dnd }
            HoverHandler { id: dndHover; cursorShape: Qt.PointingHandCursor }
        }
    }

    RowLayout {
        Layout.column: 0
        Layout.row: root.slot("count")
        visible: root.shown("count")
        Layout.fillWidth: true
        spacing: 8

        Text {
            text: Notif.unread > 0 ? WidgetPrefs.label("Новые: ", "New: ") + Notif.unread : WidgetPrefs.label("все прочитаны", "All read")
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

    Rectangle { Layout.column: 0; Layout.row: root.slot("count", 1); visible: root.shown("count"); Layout.fillWidth: true; Layout.preferredHeight: 1; color: Theme.line }

    ColumnLayout {
        Layout.column: 0
        Layout.row: root.slot("list")
        visible: root.editingKey !== ""
        Layout.fillWidth: true
        Text {
            Layout.fillWidth: true
            text: root.editingName || WidgetPrefs.label("Система", "System")
            textFormat: Text.PlainText
            elide: Text.ElideRight
            color: Theme.accent
            font.family: Theme.mono
        }
        Flow {
            Layout.fillWidth: true
            Layout.preferredHeight: childrenRect.height
            spacing: 4
            Repeater {
                model: [["sound", WidgetPrefs.label("Со звуком", "With sound")], ["silent", WidgetPrefs.label("Без звука", "Silent")], ["history", WidgetPrefs.label("Только в истории", "History only")]]
                delegate: Rectangle {
                    id: choice
                    required property var modelData
                    readonly property bool chosen: Notif.rules.modeFor(root.editingKey) === modelData[0]
                    implicitWidth: label.implicitWidth + 14
                    implicitHeight: 24
                    color: hover.hovered ? Theme.line : "transparent"
                    border.color: chosen ? Theme.accent : Theme.line
                    Text {
                        id: label
                        anchors.centerIn: parent
                        text: choice.modelData[1]
                        font.family: Theme.mono
                        font.pixelSize: Theme.fontSize - 1
                        color: choice.chosen ? Theme.accent : Theme.fg
                    }
                    HoverHandler { id: hover; cursorShape: Qt.PointingHandCursor }
                    TapHandler { onTapped: Notif.rules.setMode(root.editingKey, choice.modelData[0]) }
                }
            }
        }
        Text { visible: !!text; text: Notif.rules.error; color: Theme.warn; font.family: Theme.mono }
    }

    // ---- история ---------------------------------------------------
    ListView {
        Layout.column: 0
        Layout.row: root.slot("list", 1)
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
            AsciiFrame {
                visible: WidgetPrefs.asciiNotifications
                ink: row.modelData.urgency === 2 ? Theme.alert : row.modelData.read ? Theme.line : WidgetPrefs.asciiColor || Theme.accent
            }

            Rectangle {
                visible: !WidgetPrefs.asciiNotifications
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
                anchors.rightMargin: WidgetPrefs.asciiNotifications ? 12 : 6
                anchors.top: parent.top
                anchors.topMargin: WidgetPrefs.asciiNotifications ? 10 : 5
                spacing: 1

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 6

                    Text {
                        Layout.fillWidth: true
                        text: (row.modelData.app || WidgetPrefs.label("Система", "System")) + " ▾"
                        textFormat: Text.PlainText
                        HoverHandler { cursorShape: Qt.PointingHandCursor }
                        TapHandler {
                            onTapped: {
                                const key = row.modelData.appKey || ("name:" + (row.modelData.app || "system"))
                                root.editingName = row.modelData.app
                                root.editingKey = root.editingKey === key ? "" : key
                            }
                        }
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
        Layout.column: 0
        Layout.row: root.slot("list", 2)
        Layout.fillWidth: true
        Layout.preferredHeight: 48
        visible: Notif.history.length === 0
        text: WidgetPrefs.label("— уведомлений нет —", "— No notifications —")
        color: Theme.dim
        font.family: Theme.mono
        font.pixelSize: Theme.fontSize - 1
        horizontalAlignment: Text.AlignHCenter
        verticalAlignment: Text.AlignVCenter
    }

    Rectangle { Layout.column: 0; Layout.row: root.slot("footer"); visible: root.shown("footer"); Layout.fillWidth: true; Layout.preferredHeight: 1; color: Theme.line }

    // ---- подвал ----------------------------------------------------
    RowLayout {
        Layout.column: 0
        Layout.row: root.slot("footer", 1)
        visible: root.shown("footer")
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
                text: WidgetPrefs.label("очистить всё", "clear all")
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
