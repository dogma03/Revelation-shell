import QtQuick
import QtCore
import Quickshell

Row {
    id: row
    required property var tags
    spacing: 2
    Repeater {
        model: row.tags.length
        delegate: Row {
            id: badge
            required property int index
            readonly property var tag: row.tags[index]
            readonly property bool occupied: tag.count > 0 || tag.windows.length > 0
            spacing: 3
            leftPadding: 3
            rightPadding: 3
            Text {
                text: "[" + badge.tag.id + "]"
                font.family: Theme.mono
                font.pixelSize: Theme.fontSize
                font.bold: true
                color: Theme.accent
                anchors.verticalCenter: parent.verticalCenter
            }
            Repeater {
                model: badge.tag.apps || []
                delegate: Item {
                    id: app
                    required property string modelData
                    width: 16; height: 16
                    readonly property string icon: modelData
                        ? (DesktopEntries.heuristicLookup(modelData)?.icon || modelData) : ""
                    Image {
                        id: image
                        anchors.fill: parent
                        sourceSize: Qt.size(16, 16)
                        source: {
                            if (!app.icon) return ""
                            if (app.icon.startsWith("/"))
                                return "file://" + app.icon.split("/").map(encodeURIComponent).join("/")
                            const themed = Quickshell.iconPath(app.icon, true)
                            if (themed) return themed
                            if (app.icon.includes("/")) return ""
                            for (const size of ["scalable", "16x16", "32x32", "48x48", "128x128", "256x256"]) {
                                const path = "icons/hicolor/" + size + "/apps/" + app.icon
                                    + (size === "scalable" ? ".svg" : ".png")
                                const url = StandardPaths.locate(StandardPaths.GenericDataLocation, path)
                                if (url.toString()) return url
                            }
                            return ""
                        }
                        fillMode: Image.PreserveAspectFit
                    }
                    Text {
                        anchors.centerIn: parent
                        visible: image.status !== Image.Ready
                        text: "▣"
                        color: Theme.muted
                        font.pixelSize: 14
                    }
                }
            }
            HoverHandler { id: hover }
            WheelHandler {
                onWheel: event => {
                    if (event.angleDelta.y !== 0)
                        windows.contentY = Math.max(0, Math.min(windows.contentHeight - windows.height,
                            windows.contentY - Math.sign(event.angleDelta.y) * 30))
                }
            }
            PopupWindow {
                visible: hover.hovered
                anchor.item: badge
                anchor.edges: Theme.barPosition === "bottom" ? Edges.Top : Edges.Bottom
                anchor.gravity: anchor.edges
                implicitWidth: 390
                implicitHeight: Math.min(8, Math.max(1, badge.tag.windows.length)) * 28 + 12
                color: Theme.surface
                ListView {
                    id: windows
                    anchors.fill: parent
                    anchors.margins: 6
                    clip: true
                    model: badge.tag.windows.length ? badge.tag.windows : [badge.occupied ? "Список окон обновляется…" : "Нет окон"]
                    delegate: Text {
                        required property string modelData
                        width: windows.width
                        height: 28
                        verticalAlignment: Text.AlignVCenter
                        text: modelData
                        textFormat: Text.PlainText
                        elide: Text.ElideRight
                        color: Theme.fg
                        font.family: Theme.mono
                        font.pixelSize: Theme.fontSize
                    }
                }
            }
        }
    }
}
