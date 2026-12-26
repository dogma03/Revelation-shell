pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls.Basic as C
import Quickshell
import Quickshell.Wayland

PanelWindow {
    id: board
    required property var feed
    required property bool activity
    signal dismissed()
    ActiveOutput { id: output; requested: true }
    visible: output.ready && !WidgetPrefs.presenting
    screen: output.target
    anchors { left: true; right: true; top: true; bottom: true }
    exclusionMode: ExclusionMode.Ignore
    color: "#bb000000"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "kiroshi-board"
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive
    focusable: true

    component Caption: Text {
        textFormat: Text.PlainText
        font.family: Theme.mono
        font.pixelSize: 14
        elide: Text.ElideRight
        color: Theme.fg
    }
    MouseArea {
        anchors.fill: parent
        focus: true
        Keys.onEscapePressed: board.dismissed()
        onClicked: board.dismissed()
    }
    Rectangle {
        id: sheet
        anchors.centerIn: parent
        width: Math.min(board.width-36, board.activity ? 680 : 1600)
        height: Math.min(board.height-64, board.activity ? 720 : 940)
        color: Theme.bg
        border.color: Theme.line
        AsciiFrame { visible: WidgetPrefs.asciiShell; ink: Theme.line }
        MouseArea { anchors.fill: parent }
        Caption {
            x: 24; y: 22
            width: parent.width-116
            text: board.activity ? WidgetPrefs.label("СЕГОДНЯ  //  ПРИЛОЖЕНИЯ","TODAY  //  APPLICATIONS")
                : WidgetPrefs.label("ОБЗОР  //  ОКНА И ТЕГИ","OVERVIEW  //  WINDOWS AND TAGS")
            color: Theme.accent
            font.bold: true
            font.letterSpacing: 2
        }
        Caption {
            anchors.right: parent.right; anchors.rightMargin: 24; y: 22
            text: "[ ESC × ]"
            color: close.hovered ? Theme.accent : Theme.fg
            HoverHandler { id: close; cursorShape: Qt.PointingHandCursor }
            TapHandler { onTapped: board.dismissed() }
        }
        Loader {
            anchors { fill: parent; leftMargin: 24; rightMargin: 24; topMargin: 58; bottomMargin: 22 }
            sourceComponent: board.activity ? usage : overview
        }
    }

    Component {
        id: overview
        OverviewGrid { feed: board.feed; onDismissed: board.dismissed() }
    }
    Component {
        id: usage
        Item {
            id: today
            readonly property var log: Sys.telemetry.history
            readonly property var entries: WidgetPrefs.activityTracking ? log.apps : []
            readonly property real total: entries.reduce((sum, row) => sum+row[1],0)
            Caption {
                width: parent.width
                text: !WidgetPrefs.activityTracking ? WidgetPrefs.label("Учёт времени выключен","Tracking is off")
                    : today.log.ioError ? WidgetPrefs.label("Не удалось открыть историю", "Could not open history")
                    : !today.entries.length ? WidgetPrefs.label("Ожидание активности…","Waiting for activity…")
                    : WidgetPrefs.label("В фокусе · ","In focus · ") + today.log.duration(today.total)
                color: Theme.muted
            }
            ListView {
                anchors.fill: parent
                anchors.topMargin: 42
                spacing: 9
                clip: true
                model: today.entries
                C.ScrollBar.vertical: C.ScrollBar {}
                delegate: Item {
                    id: entry
                    required property var modelData
                    width: ListView.view.width-12
                    height: 42
                    Caption {
                        width: parent.width-195
                        text: DesktopEntries.heuristicLookup(entry.modelData[0])?.name || entry.modelData[0]
                    }
                    Caption {
                        anchors.right: parent.right
                        color: Theme.accent
                        text: today.log.duration(entry.modelData[1]) + "   "
                            + Math.round(entry.modelData[1]*100/Math.max(1,today.total))+"%"
                    }
                    Rectangle {
                        y: 26
                        height: 7
                        width: parent.width
                        color: Theme.line
                        Rectangle {
                            height: parent.height
                            color: Theme.accent
                            width: Math.max(2,parent.width*entry.modelData[1]/Math.max(1,today.entries[0]?.[1] || 1))
                        }
                    }
                }
            }
        }
    }
}
