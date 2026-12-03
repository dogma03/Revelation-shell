import QtQuick
import QtCore
import Quickshell

Row {
    id: row
    required property var tags
    spacing: 6
    clip: true

    Repeater {
        model: row.tags
        delegate: Row {
            id: badge
            required property var modelData
            readonly property var tag: modelData
            spacing: 3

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
                    width: 16
                    height: 16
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
        }
    }
}
