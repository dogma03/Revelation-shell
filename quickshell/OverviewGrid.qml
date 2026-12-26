pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls.Basic as C
import Quickshell
import Quickshell.Io
import "WindowOps.js" as Ops

Item {
    id: grid
    required property var feed
    signal dismissed()
    property var dragged: null
    property var windows: []
    property point origin
    property point cursor
    property var target: null
    property bool moving: false
    property string error: ""
    Binding {
        target: grid
        property: "windows"
        value: grid.feed.clients
        when: !grid.dragged
        restoreMode: Binding.RestoreNone
    }
    property var screens: Quickshell.screens.slice().sort((a,b) => a.x-b.x || a.y-b.y)
    readonly property int across: Math.max(1,Math.min(screens.length,Math.floor((width+16)/410)))
    function aim(point) {
        cursor = point
        if (Math.hypot(point.x-origin.x,point.y-origin.y) > 5) moving = true
        target = null
        if (!moving) return
        for (let i=0; i<outputs.count; ++i) {
            const panel = outputs.itemAt(i)
            if (!panel) continue
            for (let j=0; j<9; ++j) {
                const box = panel.boxes.itemAt(j)
                if (box && box.contains(box.mapFromItem(grid,point))) {
                    target = box
                    return
                }
            }
        }
    }
    function cancel() {
        dragged = null
        moving = false
        target = null
    }
    function act(client, output, tag) {
        const args = Ops.command(client,output,tag)
        if (!args.length || action.running) return
        error = ""
        action.ok = false
        action.closeAfter = !client || !output
        action.exec(args)
    }
    function drop() {
        if (!dragged) return
        const item = dragged, dest = target, move = moving
        // All values needed for a drop are captured before recreating delegates.
        if (!move) act(item,"",0)
        else if (dest && !(item.output === dest.output && item.tags.includes(dest.tag)))
            act(item,dest.output,dest.tag)
        cancel()
    }
    Process {
        id: action
        property bool ok: false
        property bool closeAfter: false
        stdout: StdioCollector {
            onStreamFinished: {
                try { action.ok = JSON.parse(text).success === true }
                catch (e) { action.ok = false }
            }
        }
        onExited: code => {
            if (code || !ok) grid.error = WidgetPrefs.label("MangoWM не применил команду","MangoWM rejected the action")
            else if (closeAfter) grid.dismissed()
        }
    }

    component Caption: Text {
        color: Theme.fg
        font.family: Theme.mono
        font.pixelSize: 13
        textFormat: Text.PlainText
        elide: Text.ElideRight
    }
    Caption {
        width: parent.width
        color: grid.error || grid.feed.failed ? Theme.warn : Theme.muted
        text: grid.feed.failed ? WidgetPrefs.label("Нет связи с MangoWM", "MangoWM unavailable")
            : grid.error || (!grid.feed.ready ? WidgetPrefs.label("Загрузка окон…","Loading windows…")
                : WidgetPrefs.label("Перетащи окно на тег любого экрана. Клик открывает окно или тег.",
                                     "Drag a window to any display and tag. Click a window or tag to open it."))
    }
    Flickable {
        id: view
        anchors.fill: parent
        anchors.topMargin: 32
        contentWidth: width
        contentHeight: gallery.height
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        C.ScrollBar.vertical: C.ScrollBar {}
        Grid {
            id: gallery
            columns: grid.across
            spacing: 14
            Repeater {
                id: outputs
                model: grid.screens
                Item {
                    id: monitorPane
                    required property var modelData
                    property alias boxes: boxes
                    width: Math.floor((grid.width-(grid.across-1)*gallery.spacing-8)/grid.across)
                    height: Math.max(350,Math.floor((view.height-(Math.ceil(grid.screens.length/grid.across)-1)
                        *gallery.spacing)/Math.ceil(grid.screens.length/grid.across)))
                    Caption {
                        width: parent.width
                        color: Theme.accent
                        text: "[ " + monitorPane.modelData.name + " ]  " + monitorPane.modelData.width + " × " + monitorPane.modelData.height
                    }
                    Grid {
                        id: tags
                        y: 27
                        spacing: 7
                        columns: 3
                        Repeater {
                            id: boxes
                            model: 9
                            Rectangle {
                                id: box
                                required property int index
                                readonly property int tag: index+1
                                readonly property string output: monitorPane.modelData.name
                                readonly property var clients: grid.windows.filter(c => c.output === box.output && c.tags.includes(tag))
                                readonly property bool selected: MangoTags.forOutput(box.output).some(t => t.id === tag && t.active)
                                width: Math.floor((monitorPane.width-2*tags.spacing)/3)
                                height: Math.floor((monitorPane.height-27-2*tags.spacing)/3)
                                color: grid.target === box ? Theme.wal.blend(Theme.surface,Theme.accent,0.22) : Theme.surface
                                border.width: grid.target === box ? 2 : 1
                                border.color: grid.target === box || selected ? Theme.accent : Theme.line
                                MouseArea {
                                    anchors.fill: parent
                                    onClicked: grid.act(null,box.output,box.tag)
                                }
                                Caption {
                                    x: 9; y: 7
                                    text: "[ " + box.tag + " ]"
                                    color: box.selected ? Theme.accent : Theme.muted
                                }
                                Caption {
                                    anchors.right: parent.right; anchors.rightMargin: 9; y: 7
                                    text: box.clients.length || "·"
                                    color: Theme.muted
                                }
                                ListView {
                                    id: rows
                                    anchors.fill: parent
                                    anchors.margins: 6
                                    anchors.topMargin: 31
                                    model: box.clients
                                    spacing: 4
                                    clip: true
                                    C.ScrollBar.vertical: C.ScrollBar {}
                                    delegate: Rectangle {
                                        id: tile
                                        required property var modelData
                                        width: ListView.view.width
                                        height: 40
                                        color: hit.containsMouse ? Theme.line : Theme.bg
                                        border.color: modelData.focused ? Theme.accent : "transparent"
                                        opacity: modelData.id === grid.dragged?.id ? 0.35 : 1
                                        Caption {
                                            x: 7; y: 3; width: parent.width-16
                                            text: "⠿ " + (tile.modelData.app || "#" + tile.modelData.id)
                                            color: Theme.accent
                                        }
                                        Caption {
                                            x: 7; y: 21; width: parent.width-16
                                            font.pixelSize: 11
                                            text: tile.modelData.title || "—"
                                        }
                                        MouseArea {
                                            id: hit
                                            anchors.fill: parent
                                            hoverEnabled: true
                                            preventStealing: true
                                            cursorShape: pressed ? Qt.ClosedHandCursor : Qt.OpenHandCursor
                                            onPressed: event => {
                                                grid.origin = hit.mapToItem(grid,event.x,event.y)
                                                grid.dragged = tile.modelData
                                            }
                                            onPositionChanged: event => {
                                                if (pressed) grid.aim(hit.mapToItem(grid,event.x,event.y))
                                            }
                                            onReleased: grid.drop()
                                            onCanceled: grid.cancel()
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
    }
    Timer {
        running: grid.moving && view.contentHeight > view.height
        interval: 20
        repeat: true
        onTriggered: {
            const direction = grid.cursor.y < 65 ? -1 : grid.cursor.y > grid.height-36 ? 1 : 0
            if (!direction) return
            view.contentY = Math.max(0,Math.min(view.contentHeight-view.height,view.contentY+direction*9))
            grid.aim(grid.cursor)
        }
    }
    Rectangle {
        visible: grid.moving
        x: Math.min(grid.width-width,grid.cursor.x+12)
        y: Math.min(grid.height-height,grid.cursor.y+12)
        width: 180
        height: 35
        color: Theme.accent
        Caption {
            x: 8; y: 9; width: parent.width-16
            color: Theme.bg
            text: grid.dragged?.app || "…"
        }
    }
}
