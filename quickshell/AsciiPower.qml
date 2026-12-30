pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls.Basic as C

Item {
    id: grid
    required property var actions
    signal chosen(var action)
    // The loader reads implicit size before the surrounding panel is laid out.
    // Keep it independent of button widths during live style changes.
    readonly property int columns: 3
    readonly property int spacing: 6
    readonly property int buttonHeight: 82
    readonly property int rows: Math.ceil(actions.length / columns)
    readonly property real stride: (width+spacing)/columns
    implicitWidth: 354
    implicitHeight: Math.max(0,rows*(buttonHeight+spacing)-spacing)
    property int frame: 0
    readonly property color ink: WidgetPrefs.asciiColor || Theme.accent
    FontMetrics {
        id: cells
        font.family: WidgetPrefs.asciiFont
        font.pixelSize: 12
        font.kerning: false
        font.preferShaping: false
    }
    Timer {
        interval: Math.round(380/WidgetPrefs.asciiSpeed)
        running: grid.visible && !WidgetPrefs.savingPower
        repeat: true
        onTriggered: grid.frame = (grid.frame+1)%12
    }
    function icon(key, hover) {
        const n = hover ? frame % 2 : Math.floor(frame/2) % 2
        switch (key) {
        case "lock": return "  ╭──╮  \n┌─┴──┴─┐\n│  " + (n ? "▐▌" : "▟▙") + "  │\n└──────┘"
        case "screenshot": return "┏━     ━┓\n" + (n ? "  ┌───┐  \n  └───┘  " : "    ╷    \n   ─┼─   ") + "\n┗━     ━┛"
        case "logout": return "┌────┐  \n│    │  \n│ " + (n ? "────► " : " ────►") + "\n└────┘  "
        case "suspend": return (n ? "  ╭─╮  z" : "  ╭─╮   ") + "\n ╭╯ ╰╮ z\n ╰╮  ╰╮ \n  ╰───╯ "
        case "reboot": return [" ╭──►╮ \n │   │ \n │   │ \n ╰◄──╯ ",
                               " ╭───╮ \n ▲   ▼ \n │   │ \n ╰───╯ ",
                               " ╭───╮ \n │   │ \n ▲   ▼ \n ╰───╯ "][frame%3]
        default: return (n ? "   ╻   \n ╭ ┃ ╮ " : "   ╷   \n ╭ │ ╮ ") + "\n │   │ \n ╰───╯ "
        }
    }
    Repeater {
        model: grid.actions
        C.Button {
            id: button
            required property var modelData
            required property int index
            readonly property int column: index % grid.columns
            x: Math.round(column*grid.stride)
            y: Math.floor(index/grid.columns)*(grid.buttonHeight+grid.spacing)
            width: Math.max(0, Math.round((column+1)*grid.stride)-grid.spacing-x)
            height: grid.buttonHeight
            padding: 4
            hoverEnabled: true
            readonly property bool hot: hovered || visualFocus
            readonly property color tone: modelData.danger ? Theme.alert : grid.ink
            text: WidgetPrefs.language === "en" ? modelData.label : ({
                lock:"Блокировка", screenshot:"Снимок", logout:"Выход",
                suspend:"Сон", reboot:"Перезапуск", shutdown:"Выключение"
            })[modelData.label]
            Accessible.name: text
            onClicked: grid.chosen(modelData)
            contentItem: Column {
                spacing: 4
                Text {
                    // Center the complete cell grid. Centering individual rows
                    // drops their trailing spaces and moves the drawing.
                    objectName: "powerIcon-" + button.modelData.label
                    anchors.horizontalCenter: parent.horizontalCenter
                    width: cells.advanceWidth("0") * text.indexOf("\n")
                    height: 53
                    topPadding: 4
                    verticalAlignment: Text.AlignVCenter
                    horizontalAlignment: Text.AlignLeft
                    font: cells.font
                    lineHeightMode: Text.FixedHeight
                    lineHeight: 12
                    textFormat: Text.PlainText
                    color: button.hot ? Theme.fg : button.tone
                    text: grid.icon(button.modelData.label, button.hot)
                }
                Text {
                    width: parent.width
                    text: button.text
                    font.family: WidgetPrefs.asciiFont
                    font.pixelSize: 11
                    minimumPixelSize: 8
                    fontSizeMode: Text.HorizontalFit
                    horizontalAlignment: Text.AlignHCenter
                    color: button.hot ? button.tone : Theme.fg
                }
            }
            background: Rectangle {
                color: button.hot ? Theme.line : Theme.bg
                AsciiFrame { ink: button.hot ? button.tone : Theme.line }
            }
        }
    }
}
