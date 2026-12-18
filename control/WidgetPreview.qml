pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import QtQuick.Controls.Basic as C

ColumnLayout {
    id: editor
    required property var theme
    required property var viewport
    property var dragged: null
    property point cursor
    property int target: -1
    property int insertion: -1
    spacing: 8

    function aim(point) {
        cursor = point
        target = -1
        for (const zone of [topLeft, topRight, bottomLeft, bottomRight, hidden]) {
            const local = zone.mapFromItem(viewport, point)
            if (!zone.contains(local)) continue
            target = zone.number
            insertion = zone.gap(local)
            return
        }
    }
    function cancel() {
        dragged = null
        target = -1
    }
    onVisibleChanged: if (!visible) cancel()
    Timer {
        interval: 20
        repeat: true
        running: !!editor.dragged
        onTriggered: {
            const view = editor.viewport
            const dy = editor.cursor.y < 32 ? -8 : editor.cursor.y > view.height - 32 ? 8 : 0
            if (!dy) return
            view.contentY = Math.max(0, Math.min(view.contentHeight - view.height, view.contentY + dy))
            editor.aim(editor.cursor)
        }
    }
    component Caption: Text {
        font.family: editor.theme.mono
        font.pixelSize: 12
        color: editor.theme.muted
        textFormat: Text.PlainText
    }
    component Zone: Rectangle {
        id: zone
        required property int number
        objectName: "widget-zone-" + number
        readonly property bool active: editor.target === number
        readonly property var entries: WidgetPrefs.widgetZones[number]
        Layout.fillWidth: true
        Layout.fillHeight: true
        Layout.preferredWidth: 1
        implicitHeight: Math.max(72, flow.implicitHeight + 40)
        color: active ? editor.theme.hoverColor : editor.theme.color
        border.color: active ? editor.theme.accent : editor.theme.line
        function gap(local) {
            const p = flow.mapFromItem(zone, local)
            for (let i = 0; i < cards.count; ++i) {
                const item = cards.itemAt(i)
                if (!item) continue
                if (number && p.y < item.y + item.height / 2) return i
                if (!number && (p.y < item.y || (p.y < item.y + item.height && p.x < item.x + item.width / 2))) return i
            }
            return cards.count
        }
        Caption {
            x: 9; y: 7
            text: (zone.number ? WidgetPrefs.positions[zone.number] : WidgetPrefs.label("Скрытые виджеты", "Hidden widgets")) + "  ·  " + cards.count
            color: zone.active ? editor.theme.accent : editor.theme.muted
        }
        Flow {
            id: flow
            x: 9; y: 30
            width: Math.max(1, parent.width - 18)
            spacing: 4
            Repeater {
                id: cards
                model: zone.entries
                Rectangle {
                    id: chip
                    required property var modelData
                    required property int index
                    objectName: "widget-" + modelData[0]
                    width: zone.number ? flow.width : Math.min(flow.width, label.implicitWidth + 34)
                    height: 25
                    color: mouse.containsMouse ? editor.theme.hoverColor : editor.theme.surface
                    opacity: editor.dragged?.[0] === modelData[0] ? 0.35 : 1
                    Caption {
                        x: 6
                        anchors.verticalCenter: parent.verticalCenter
                        text: "⠿"
                        color: editor.theme.accent
                    }
                    Caption {
                        id: label
                        x: 22
                        anchors.verticalCenter: parent.verticalCenter
                        width: parent.width - 26
                        text: chip.modelData[1]
                        color: editor.theme.ink
                        elide: Text.ElideRight
                    }
                    Rectangle {
                        readonly property bool lastGap: chip.index === cards.count - 1 && editor.insertion === cards.count
                        visible: zone.active && (editor.insertion === chip.index || lastGap)
                        color: editor.theme.accent
                        width: zone.number ? chip.width : 2
                        height: zone.number ? 2 : chip.height
                        x: zone.number ? 0 : lastGap ? chip.width + 1 : -3
                        y: zone.number ? (lastGap ? chip.height + 1 : -3) : 0
                    }
                    C.ToolTip.visible: label.truncated && mouse.containsMouse && !editor.dragged
                    C.ToolTip.text: chip.modelData[1]
                    MouseArea {
                        id: mouse
                        anchors.fill: parent
                        preventStealing: true
                        hoverEnabled: true
                        cursorShape: pressed ? Qt.ClosedHandCursor : Qt.OpenHandCursor
                        property point start
                        onPressed: e => start = mapToItem(editor.viewport, e.x, e.y)
                        onPositionChanged: e => {
                            if (!pressed) return
                            const p = mapToItem(editor.viewport, e.x, e.y)
                            if (!editor.dragged && Math.hypot(p.x - start.x, p.y - start.y) < Qt.styleHints.startDragDistance) return
                            editor.dragged = chip.modelData
                            editor.aim(p)
                        }
                        onCanceled: editor.cancel()
                        onReleased: e => {
                            if (!editor.dragged) return
                            editor.aim(mapToItem(editor.viewport, e.x, e.y))
                            const key = chip.modelData[0], to = editor.target, gap = editor.insertion
                            editor.cancel()
                            if (to >= 0) WidgetPrefs.placeWidget(key, to, gap)
                        }
                    }
                }
            }
        }
        Caption {
            visible: !cards.count
            x: 10; y: 36
            text: WidgetPrefs.label("Перетащи сюда", "Drop here")
        }
    }
    Caption {
        Layout.fillWidth: true
        wrapMode: Text.Wrap
        text: WidgetPrefs.desktopWidgetsEnabled
            ? WidgetPrefs.label("Перетаскивай виджеты между углами и меняй их порядок. Чтобы скрыть виджет, перенеси его вниз.", "Drag widgets between corners or reorder them. Move a widget below to hide it.")
            : WidgetPrefs.label("Виджеты скрыты текущим режимом. Раскладку можно настроить заранее.", "The current mode hides widgets. You can still edit their layout.")
    }
    GridLayout {
        id: desktop
        z: 1
        columns: 2
        Layout.fillWidth: true
        columnSpacing: 6
        rowSpacing: 6
        Zone { id: topLeft; number: 1; z: 10 }
        Zone { id: topRight; number: 2 }
        Zone { id: bottomLeft; number: 3 }
        Zone { id: bottomRight; number: 4 }
    }
    Zone { id: hidden; number: 0 }
    Rectangle {
        parent: topLeft
        z: 10
        visible: !!editor.dragged
        readonly property point pos: topLeft.mapFromItem(editor.viewport, editor.cursor)
        x: Math.max(0, Math.min(desktop.width - width, pos.x + 10))
        y: pos.y - height - 4
        width: caption.implicitWidth + 18
        height: 26
        color: editor.theme.accent
        Caption {
            id: caption
            anchors.centerIn: parent
            text: editor.dragged?.[1] || ""
            color: editor.theme.color
        }
    }
}
