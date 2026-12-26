pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Io

ListView {
    id: events
    required property var theme
    implicitHeight: count ? Math.min(contentHeight,210) : 24
    clip: true
    model: []
    FileView {
        id: logFile
        path: (Quickshell.env("XDG_STATE_HOME") || Quickshell.env("HOME")+"/.local/state")+"/kiroshi/shell-stalls.json"
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoadFailed: events.model = []
        onLoaded: {
            try {
                const rows = JSON.parse(text())
                events.model = rows.filter(r => Array.isArray(r) && r.length===4 && r.every(Number.isFinite)
                    && r[0]<=Date.now() && r[0]>Date.now()-86400000).slice(-48).reverse()
            } catch(e) { events.model=[] }
        }
    }
    component Caption: Text {
        height: parent.height
        verticalAlignment: Text.AlignVCenter
        elide: Text.ElideRight
        color: events.theme.ink
        font.family: events.theme.mono
        font.pixelSize: 12
    }
    Caption {
        visible: !events.count
        width: parent.width
        height: 24
        color: events.theme.muted
        text: WidgetPrefs.label("За сутки нет записей","No entries in the past 24 hours")
    }
    delegate: Rectangle {
        id: row
        required property var modelData
        required property int index
        width: ListView.view.width
        height: 30
        color: index%2 ? events.theme.color : events.theme.surface
        Caption {
            x: 6; width: parent.width*0.25-6
            text: Qt.formatTime(new Date(row.modelData[0]),"hh:mm:ss")
        }
        Caption {
            x: parent.width*0.25; width: parent.width*0.27
            text: "+" + row.modelData[1] + WidgetPrefs.label(" мс"," ms")
            color: events.theme.accent
        }
        Caption {
            x: parent.width*0.52; width: parent.width*0.24
            text: WidgetPrefs.label("ЦП ","CPU ")+row.modelData[2]+"%"
        }
        Caption {
            x: parent.width*0.76; width: parent.width*0.24
            text: WidgetPrefs.label("ОЗУ ","RAM ")+row.modelData[3]+"%"
        }
    }
}
