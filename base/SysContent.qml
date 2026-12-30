import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io

// Содержимое панели «система»: топ процессов + быстрые действия.
PanelStack {
    id: root
    panelKey: "system"
    gap: 6

    property var processRows: []

    Runner { id: runner }

    function uptimeText() {
        const s = Sys.telemetry.uptime
        const d = Math.floor(s / 86400)
        const h = Math.floor((s % 86400) / 3600)
        const m = Math.floor((s % 3600) / 60)
        if (d > 0) return d + WidgetPrefs.label(" д ", "d ") + h + WidgetPrefs.label(" ч", "h")
        if (h > 0) return h + WidgetPrefs.label(" ч ", "h ") + m + WidgetPrefs.label(" мин", "m")
        return m + WidgetPrefs.label(" мин", "m")
    }

    Process {
        id: psProc
        // Keep ps percentages and ordering without a shell and a head
        // process on every refresh. Parse only the eight visible rows.
        command: ["ps", "-eo", "pcpu=,pmem=,comm=", "--sort=-pcpu"]
        stdout: StdioCollector {
            onStreamFinished: {
                const out = text.trim()
                if (out === "") {
                    root.processRows = []
                    return
                }
                root.processRows = out.split("\n", 8).map(line => {
                    const p = line.trim().split(/\s+/)
                    return { cpu: p[0], mem: p[1], name: p.slice(2).join(" ") }
                })
            }
        }
    }

    Timer {
        interval: 1000 * Math.max(1, WidgetPrefs.interval(Theme.telemetryPanelInterval, true))
        running: Ui.sysOpen && !WidgetPrefs.sessionLocked
        repeat: true
        triggeredOnStart: true
        onTriggered: {
            if (!psProc.running)
                psProc.running = true
        }
    }

    // ---- шапка -----------------------------------------------------
    RowLayout {
        Layout.column: 0
        Layout.row: root.slot("header")
        visible: root.shown("header")
        Layout.fillWidth: true
        spacing: 8

        Text {
            text: WidgetPrefs.label("СИСТЕМА // ПРОЦЕССЫ", "SYSTEM // TOP")
            color: Theme.accent
            font.family: Theme.mono
            font.pixelSize: Theme.fontSize
            font.letterSpacing: 2
        }
        Item { Layout.fillWidth: true }
        Text {
            text: WidgetPrefs.label("в работе ", "up ") + root.uptimeText()
            color: Theme.dim
            font.family: Theme.mono
            font.pixelSize: Theme.fontSize - 1
        }
    }

    Rectangle { Layout.column: 0; Layout.row: root.slot("header", 1); visible: root.shown("header"); Layout.fillWidth: true; Layout.preferredHeight: 1; color: Theme.line }

    // ---- колонки ---------------------------------------------------
    RowLayout {
        Layout.column: 0
        Layout.row: root.slot("labels")
        visible: root.shown("labels")
        Layout.fillWidth: true
        spacing: 8
        Text { Layout.preferredWidth: 22; text: "#"; color: Theme.dim; font.family: Theme.mono; font.pixelSize: Theme.fontSize - 1 }
        Text { Layout.fillWidth: true; text: WidgetPrefs.label("процесс", "process"); color: Theme.dim; font.family: Theme.mono; font.pixelSize: Theme.fontSize - 1 }
        Text { Layout.preferredWidth: 48; horizontalAlignment: Text.AlignRight; text: WidgetPrefs.label("ЦП", "cpu"); color: Theme.dim; font.family: Theme.mono; font.pixelSize: Theme.fontSize - 1 }
        Text { Layout.preferredWidth: 48; horizontalAlignment: Text.AlignRight; text: WidgetPrefs.label("ОЗУ", "mem"); color: Theme.dim; font.family: Theme.mono; font.pixelSize: Theme.fontSize - 1 }
    }

    // ---- процессы --------------------------------------------------
    Text {
        Layout.column: 0
        Layout.row: root.slot("list")
        Layout.fillWidth: true
        visible: !root.processRows.length
        text: WidgetPrefs.label("Пока нет данных о процессах","No process data yet")
        font.family: Theme.mono
        font.pixelSize: Theme.fontSize
        color: Theme.muted
    }
    Repeater {
        model: root.processRows.length

        delegate: RowLayout {
            Layout.column: 0
            Layout.row: root.slot("list", procRow.index + 1)
            id: procRow
            required property int index
            readonly property var entry: root.processRows[index] || {name:"", cpu:"", mem:""}

            Layout.fillWidth: true
            spacing: 8

            Text {
                Layout.preferredWidth: 22
                text: (procRow.index + 1 < 10 ? "0" : "") + (procRow.index + 1)
                color: Theme.dim
                font.family: Theme.mono
                font.pixelSize: Theme.fontSize - 1
            }
            Text {
                Layout.fillWidth: true
                textFormat: Text.PlainText
                text: procRow.entry.name
                elide: Text.ElideRight
                color: Theme.fg
                font.family: Theme.mono
                font.pixelSize: Theme.fontSize - 1
            }
            Text {
                Layout.preferredWidth: 48
                horizontalAlignment: Text.AlignRight
                text: procRow.entry.cpu + "%"
                color: Number(procRow.entry.cpu) > 50 ? Theme.warn : Theme.muted
                font.family: Theme.mono
                font.pixelSize: Theme.fontSize - 1
            }
            Text {
                Layout.preferredWidth: 48
                horizontalAlignment: Text.AlignRight
                text: procRow.entry.mem + "%"
                color: Theme.dim
                font.family: Theme.mono
                font.pixelSize: Theme.fontSize - 1
            }
        }
    }

    Rectangle { Layout.column: 0; Layout.row: root.slot("footer"); visible: root.shown("footer"); Layout.fillWidth: true; Layout.preferredHeight: 1; color: Theme.line }

    // ---- действия ---------------------------------------------------
    RowLayout {
        Layout.column: 0
        Layout.row: root.slot("footer", 1)
        visible: root.shown("footer")
        Layout.fillWidth: true
        spacing: 8

        Rectangle {
            id: btopBtn
            implicitWidth: btopLbl.implicitWidth + 18
            implicitHeight: 22
            color: btopHover.hovered ? Theme.line : "transparent"
            border.width: 1
            border.color: Theme.line

            Text {
                id: btopLbl
                anchors.centerIn: parent
                text: "btop"
                color: btopHover.hovered ? Theme.fg : Theme.muted
                font.family: Theme.mono
                font.pixelSize: Theme.fontSize - 1
            }
            TapHandler {
                onTapped: {
                    Ui.closeAll()
                    runner.run(["kitty", "-e", "btop"])
                }
            }
            HoverHandler { id: btopHover; cursorShape: Qt.PointingHandCursor }
        }

        Rectangle {
            implicitWidth: htopLbl.implicitWidth + 18
            implicitHeight: 22
            color: killerHover.hovered ? Theme.line : "transparent"
            border.width: 1
            border.color: Theme.line

            Text {
                id: htopLbl
                anchors.centerIn: parent
                text: WidgetPrefs.label("завершить самый нагруженный", "kill heaviest")
                color: killerHover.hovered ? Theme.fg : Theme.muted
                font.family: Theme.mono
                font.pixelSize: Theme.fontSize - 1
            }
            TapHandler {
                onTapped: {
                    const w = root.processRows.length > 0 ? root.processRows[0].name : ""
                    if (w === "")
                        return
                    // pkill accepts a regular expression. Treat the displayed
                    // name literally, including spaces and punctuation.
                    runner.run(["pkill", "-TERM", "-x", "--", w.replace(/[.*+?^$(){}|[\]\\]/g, "\\$&")])
                }
            }
            HoverHandler { id: killerHover; cursorShape: Qt.PointingHandCursor }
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
