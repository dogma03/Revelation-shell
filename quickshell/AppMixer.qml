import QtQuick
import QtQuick.Layouts
import QtQuick.Controls.Basic
import Quickshell.Services.Pipewire

ColumnLayout {
    id: mixer
    required property real maxListHeight
    readonly property var streams: Pipewire.nodes.values.filter(n => n.type === PwNodeType.AudioOutStream && n.audio)
    PwObjectTracker { objects: mixer.streams }

    readonly property var apps: {
        const groups = new Map()
        for (const node of streams) {
            if (!node.ready) continue
            const props = node.properties || {}
            const name = props["application.name"] || props["application.process.binary"]
                         || node.description || node.name || (WidgetPrefs.label("Поток ", "Stream ") + node.id)
            const key = props["application.id"] || props["application.process.binary"] || name
            if (!groups.has(key)) groups.set(key, { name: name, nodes: [] })
            groups.get(key).nodes.push(node)
        }
        return Array.from(groups.values()).sort((a, b) => a.name.localeCompare(b.name))
    }

    Text {
        visible: !mixer.apps.length
        text: WidgetPrefs.label("Нет приложений с активным звуком", "No apps playing audio")
        color: Theme.muted
        font.family: Theme.mono
    }
    ListView {
        id: list
        Layout.fillWidth: true
        Layout.preferredHeight: Math.min(count * 60, mixer.maxListHeight)
        model: mixer.apps
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        delegate: ColumnLayout {
            id: row
            required property var modelData
            readonly property var nodes: modelData.nodes
            readonly property bool muted: nodes.every(n => n?.audio?.muted)
            readonly property real level: nodes.reduce((sum, n) => sum + (n?.audio?.volume || 0), 0) / nodes.length
            width: list.width
            height: 60
            spacing: 0
            RowLayout {
                Layout.fillWidth: true
                Text {
                    Layout.fillWidth: true
                    text: row.modelData.name
                    textFormat: Text.PlainText
                    elide: Text.ElideRight
                    font.family: Theme.mono
                    color: Theme.fg
                }
                Text {
                    text: Math.round(row.level * 100) + "%"
                    color: Theme.muted
                    font.family: Theme.mono
                }
                Button {
                    text: row.muted ? WidgetPrefs.label("Включить", "Unmute") : WidgetPrefs.label("Заглушить", "Mute")
                    id: muteButton
                    leftPadding: 9
                    rightPadding: 9
                    contentItem: Text {
                        text: muteButton.text
                        color: row.muted ? Theme.bg : Theme.fg
                        font.family: Theme.mono
                        font.pixelSize: Theme.fontSize
                    }
                    background: Rectangle {
                        color: row.muted ? Theme.accent : Theme.bg
                        border.color: muteButton.hovered || muteButton.visualFocus ? Theme.accent : Theme.line
                    }
                    onClicked: {
                        const mute = !row.muted
                        for (const node of row.nodes)
                            if (node?.audio) node.audio.muted = mute
                    }
                }
            }
            Slider {
                Layout.fillWidth: true
                id: slider
                implicitHeight: 22
                leftPadding: 5
                rightPadding: 5
                background: Rectangle {
                    x: slider.leftPadding
                    anchors.verticalCenter: parent.verticalCenter
                    width: slider.availableWidth
                    height: 3
                    color: Theme.line
                    Rectangle { width: parent.width * slider.visualPosition; height: parent.height; color: Theme.accent }
                }
                handle: Rectangle {
                    x: slider.leftPadding + slider.visualPosition * (slider.availableWidth - width)
                    anchors.verticalCenter: parent.verticalCenter
                    width: 8
                    height: 14
                    color: row.muted ? Theme.muted : Theme.accent
                    border.color: slider.visualFocus ? Theme.fg : color
                }
                from: 0
                to: 1
                value: row.level
                Accessible.name: WidgetPrefs.label("Громкость ", "Volume ") + row.modelData.name
                onMoved: {
                    const level = value
                    for (const node of row.nodes)
                        if (node?.audio) node.audio.volume = level
                }
            }
        }
    }
}
