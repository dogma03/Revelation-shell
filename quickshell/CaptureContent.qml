pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts

PanelStack {
    id: panel
    panelKey: "capture"
    gap: 8
    component Caption: Text {
        font.family: Theme.mono
        font.pixelSize: Theme.fontSize
        color: Theme.fg
        textFormat: Text.PlainText
        elide: Text.ElideRight
    }
    Caption {
        Layout.column: 0
        Layout.row: panel.slot("header")
        visible: panel.shown("header")
        Layout.fillWidth: true
        text: WidgetPrefs.label("ДОСТУП К УСТРОЙСТВАМ","ACTIVE CAPTURE")
        color: Theme.accent
        font.bold: true
    }
    Caption {
        Layout.column: 0
        Layout.row: panel.slot("list")
        Layout.fillWidth: true
        visible: !CaptureFeed.streams.length || CaptureFeed.unavailable
        wrapMode: Text.Wrap
        text: CaptureFeed.unavailable ? WidgetPrefs.label("Сведения PipeWire недоступны","PipeWire data unavailable")
            : WidgetPrefs.label("Нет активных потоков","No active streams")
    }
    ListView {
        Layout.column: 0
        Layout.row: panel.slot("list", 1)
        Layout.fillWidth: true
        Layout.preferredHeight: Math.min(232,contentHeight)
        visible: count > 0
        clip: true
        model: CaptureFeed.streams
        delegate: Item {
            id: row
            required property var modelData
            height: 29
            width: ListView.view.width
            Caption {
                id: kind
                anchors.verticalCenter: parent.verticalCenter
                color: Theme.warn
                text: ({mic:WidgetPrefs.label("Микрофон","Mic"),camera:WidgetPrefs.label("Камера","Camera"),
                    screen:WidgetPrefs.label("Экран","Screen"),video:WidgetPrefs.label("Видео","Video")})[row.modelData.kind]
            }
            Caption {
                anchors.verticalCenter: parent.verticalCenter
                anchors.left: kind.right
                anchors.leftMargin: 14
                anchors.right: parent.right
                horizontalAlignment: Text.AlignRight
                text: WidgetPrefs.presenting ? "•••" : row.modelData.app || WidgetPrefs.label("Неизвестно","Unknown")
            }
        }
    }
    Caption {
        Layout.column: 0
        Layout.row: panel.slot("footer")
        visible: panel.shown("footer")
        Layout.fillWidth: true
        wrapMode: Text.Wrap
        text: WidgetPrefs.label("Видны доступные потоки PipeWire и открытые устройства камеры V4L2.","Shows visible PipeWire streams and open V4L2 camera devices.")
        color: Theme.muted
        font.pixelSize: Theme.fontSize-1
    }
}
