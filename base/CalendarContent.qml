import QtQuick
import QtQuick.Layouts

// Содержимое панели-календаря.
PanelStack {
    id: root
    panelKey: "calendar"
    gap: 6

    property date today: new Date()
    property date viewDate: new Date()

    readonly property int vYear: viewDate.getFullYear()
    readonly property int vMonth: viewDate.getMonth()

    readonly property var cells: {
        const first = (new Date(vYear, vMonth, 1).getDay() - WidgetPrefs.locale.firstDayOfWeek + 7) % 7
        const days = new Date(vYear, vMonth + 1, 0).getDate()
        const out = []
        for (let i = 0; i < first; i++)
            out.push(0)
        for (let d = 1; d <= days; d++)
            out.push(d)
        while (out.length % 7 !== 0)
            out.push(0)
        return out
    }

    readonly property var weekdays: [0,1,2,3,4,5,6].map(day => WidgetPrefs.locale.dayName((day + WidgetPrefs.locale.firstDayOfWeek) % 7, Locale.ShortFormat))

    readonly property var monthNames: [
        WidgetPrefs.label("ЯНВАРЬ", "JANUARY"), WidgetPrefs.label("ФЕВРАЛЬ", "FEBRUARY"), WidgetPrefs.label("МАРТ", "MARCH"), WidgetPrefs.label("АПРЕЛЬ", "APRIL"), WidgetPrefs.label("МАЙ", "MAY"), WidgetPrefs.label("ИЮНЬ", "JUNE"),
        WidgetPrefs.label("ИЮЛЬ", "JULY"), WidgetPrefs.label("АВГУСТ", "AUGUST"), WidgetPrefs.label("СЕНТЯБРЬ", "SEPTEMBER"), WidgetPrefs.label("ОКТЯБРЬ", "OCTOBER"), WidgetPrefs.label("НОЯБРЬ", "NOVEMBER"), WidgetPrefs.label("ДЕКАБРЬ", "DECEMBER")
    ]

    function shift(delta) {
        root.viewDate = new Date(root.vYear, root.vMonth + delta, 1)
    }

    function isToday(d) {
        return d !== 0
            && d === root.today.getDate()
            && root.vMonth === root.today.getMonth()
            && root.vYear === root.today.getFullYear()
    }

    Timer {
        interval: 60000
        running: true
        repeat: true
        onTriggered: root.today = new Date()
    }

    // ---- шапка -----------------------------------------------------
    RowLayout {
        Layout.column: 0
        Layout.row: root.slot("header")
        visible: root.shown("header")
        Layout.fillWidth: true
        spacing: 8

        Text {
            text: "‹"
            color: leftHover.hovered ? Theme.accent : Theme.dim
            font.family: Theme.mono
            font.pixelSize: Theme.fontSize + 4
            TapHandler { onTapped: root.shift(-1) }
            HoverHandler { id: leftHover; cursorShape: Qt.PointingHandCursor }
        }

        Text {
            Layout.fillWidth: true
            horizontalAlignment: Text.AlignHCenter
            text: root.monthNames[root.vMonth] + "  " + root.vYear
            color: Theme.accent
            font.family: Theme.mono
            font.pixelSize: Theme.fontSize
            font.letterSpacing: 1
        }

        Text {
            text: "›"
            color: rightHover.hovered ? Theme.accent : Theme.dim
            font.family: Theme.mono
            font.pixelSize: Theme.fontSize + 4
            TapHandler { onTapped: root.shift(1) }
            HoverHandler { id: rightHover; cursorShape: Qt.PointingHandCursor }
        }
    }

    Rectangle { Layout.column: 0; Layout.row: root.slot("header", 1); visible: root.shown("header"); Layout.fillWidth: true; Layout.preferredHeight: 1; color: Theme.line }

    // ---- дни недели -------------------------------------------------
    RowLayout {
        Layout.column: 0
        Layout.row: root.slot("week")
        visible: root.shown("week")
        Layout.fillWidth: true
        spacing: 0

        Repeater {
            model: root.weekdays

            delegate: Text {
                required property var modelData
                Layout.fillWidth: true
                horizontalAlignment: Text.AlignHCenter
                text: modelData
                color: Theme.dim
                font.family: Theme.mono
                font.pixelSize: Theme.fontSize - 2
            }
        }
    }

    // ---- сетка ------------------------------------------------------
    Grid {
        Layout.column: 0
        Layout.row: root.slot("days")
        Layout.fillWidth: true
        Layout.alignment: Qt.AlignHCenter
        columns: 7
        spacing: 0

        Repeater {
            model: root.cells

            delegate: Item {
                required property var modelData
                required property int index

                width: 40
                height: 24

                Text {
                    anchors.centerIn: parent
                    text: modelData === 0 ? "" : modelData
                    color: root.isToday(modelData) ? Theme.bg
                         : (index % 7 === 0 || index % 7 === 6) ? Theme.muted
                         : Theme.fg
                    font.family: Theme.mono
                    font.pixelSize: Theme.fontSize - 1
                    font.bold: root.isToday(modelData)
                }

                Rectangle {
                    anchors.centerIn: parent
                    width: 24
                    height: 20
                    z: -1
                    visible: root.isToday(modelData)
                    color: Theme.accent
                }
            }
        }
    }

    Rectangle { Layout.column: 0; Layout.row: root.slot("today"); visible: root.shown("today"); Layout.fillWidth: true; Layout.preferredHeight: 1; color: Theme.line }

    // ---- подвал -----------------------------------------------------
    RowLayout {
        Layout.column: 0
        Layout.row: root.slot("today", 1)
        visible: root.shown("today")
        Layout.fillWidth: true

        Text {
            text: root.today.toLocaleDateString(WidgetPrefs.locale, Locale.ShortFormat)
            color: Theme.muted
            font.family: Theme.mono
            font.pixelSize: Theme.fontSize - 1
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
