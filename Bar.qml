import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Hyprland
import Quickshell.Services.SystemTray
import Quickshell.Widgets

// Одна панель = один монитор. Экземпляры создаются в shell.qml
// через Variants по Quickshell.screens.
PanelWindow {
    id: bar

    required property var modelData          // ShellScreen
    screen: modelData

    readonly property var mon: Hyprland.monitorFor(screen)
    readonly property bool onFocusedScreen: mon ? mon.focused : true

    anchors.top: Theme.barPosition === "top"
    anchors.bottom: Theme.barPosition === "bottom"
    anchors.left: true
    anchors.right: true

    implicitHeight: Theme.barHeight
    exclusiveZone: Theme.barHeight
    color: "transparent"

    SystemClock {
        id: clock
        precision: SystemClock.Minutes
    }

    Runner { id: playerRunner }
    Runner { id: volumeRunner }

    function weekdayKanji(d) {
        return ["日", "月", "火", "水", "木", "金", "土"][d.getDay()]
    }

    function clockText(d) {
        const time = Qt.formatDateTime(d, "hh:mm")
        const date = Qt.formatDateTime(d, "dd.MM")
        return Theme.kanjiWeekday ? weekdayKanji(d) + "  " + date + "  " + time
                                  : date + "  " + time
    }

    // фон-пластина + волосяная линия со стороны рабочего стола
    Rectangle {
        anchors.fill: parent
        color: Theme.bg
    }
    Rectangle {
        anchors.left: parent.left
        anchors.right: parent.right
        height: 1
        color: Theme.line
        visible: Theme.barPosition === "top"
        anchors.bottom: parent.bottom
    }
    Rectangle {
        anchors.left: parent.left
        anchors.right: parent.right
        height: 1
        color: Theme.line
        visible: Theme.barPosition === "bottom"
        anchors.top: parent.top
    }

    // маленькая строка-метка:  tag value
    component Stat: RowLayout {
        id: stat
        property string tag: ""
        property string val: ""
        property color valColor: Theme.fg
        signal clicked

        spacing: 4
        Text {
            text: stat.tag
            color: Theme.dim
            font.family: Theme.mono
            font.pixelSize: Theme.fontSize
        }
        Text {
            text: stat.val
            color: stat.valColor
            font.family: Theme.mono
            font.pixelSize: Theme.fontSize
        }

        TapHandler { onTapped: stat.clicked() }
        HoverHandler { cursorShape: Qt.PointingHandCursor }
    }

    RowLayout {
        anchors.fill: parent
        anchors.leftMargin: Theme.pad
        anchors.rightMargin: Theme.pad
        spacing: Theme.gap

        // ---- логотип: клик открывает лаунчер --------------------------
        Text {
            visible: Theme.brand !== ""
            Layout.alignment: Qt.AlignVCenter
            text: Theme.brand
            color: brandHover.hovered ? Theme.fg : Theme.accent
            font.family: Theme.ui
            font.pixelSize: Theme.fontSize
            font.bold: true
            font.letterSpacing: 2

            TapHandler { onTapped: Ui.toggleLauncher() }
            HoverHandler { id: brandHover; cursorShape: Qt.PointingHandCursor }
        }

        Rectangle {
            visible: Theme.brand !== ""
            Layout.alignment: Qt.AlignVCenter
            Layout.preferredWidth: 1
            Layout.preferredHeight: 13
            color: Theme.line
        }

        // ---- воркспейсы ---------------------------------------------
        Row {
            Layout.alignment: Qt.AlignVCenter
            spacing: 2

            Repeater {
                model: Hyprland.workspaces

                delegate: Text {
                    required property var modelData

                    readonly property bool hasWindows: modelData.toplevels.values.length > 0
                    readonly property string label: modelData.id < 0 ? modelData.name
                                                                    : String(modelData.id)

                    text: "[" + label + "]"
                    color: modelData.focused ? Theme.accent
                         : hasWindows ? Theme.fg
                         : Theme.dim
                    font.family: Theme.mono
                    font.pixelSize: Theme.fontSize
                    font.bold: modelData.focused
                    opacity: hasWindows || modelData.focused ? 1.0 : 0.6

                    TapHandler {
                        onTapped: Hyprland.dispatch("workspace " + modelData.name)
                    }
                    HoverHandler { cursorShape: Qt.PointingHandCursor }
                }
            }
        }

        Rectangle {
            Layout.alignment: Qt.AlignVCenter
            Layout.preferredWidth: 1
            Layout.preferredHeight: 13
            color: Theme.line
        }

        // ---- заголовок активного окна --------------------------------
        Text {
            Layout.fillWidth: true
            Layout.minimumWidth: 40
            Layout.alignment: Qt.AlignVCenter
            elide: Text.ElideRight
            textFormat: Text.PlainText
            text: {
                if (!bar.onFocusedScreen)
                    return bar.mon ? bar.mon.name : ""
                const t = Hyprland.activeToplevel ? Hyprland.activeToplevel.title : ""
                return t === "" ? "" : "▸ " + t
            }
            color: bar.onFocusedScreen ? Theme.muted : Theme.dim
            font.family: Theme.mono
            font.pixelSize: Theme.fontSize
        }

        // ---- сейчас играет (playerctl) --------------------------------
        Row {
            visible: Theme.showMedia && Sys.media.active
            Layout.alignment: Qt.AlignVCenter
            Layout.maximumWidth: Theme.mediaMaxWidth
            spacing: 6

            Text {
                width: 12
                text: Sys.media.playing ? "❚❚" : "▶"
                color: Theme.accent
                font.family: Theme.mono
                font.pixelSize: Theme.fontSize - 1
            }
            Text {
                width: Math.min(implicitWidth, Theme.mediaMaxWidth - 22)
                text: {
                    const t = Sys.media.title
                    const a = Sys.media.artist
                    return a !== "" ? a + " — " + t : t
                }
                elide: Text.ElideRight
                textFormat: Text.PlainText
                color: Theme.muted
                font.family: Theme.mono
                font.pixelSize: Theme.fontSize
            }

            TapHandler {
                onTapped: playerRunner.run(["bash", Quickshell.shellPath("scripts/media-ctl.sh"), "play-pause"])
            }
            WheelHandler {
                onWheel: wheel => playerRunner.run(["bash", Quickshell.shellPath("scripts/media-ctl.sh"),
                                                    wheel.angleDelta.y > 0 ? "previous" : "next"])
            }
            HoverHandler { cursorShape: Qt.PointingHandCursor }
        }

        // ---- громкость (wpctl) ---------------------------------------
        Row {
            visible: Theme.showVolume && Sys.volume.pct >= 0
            Layout.alignment: Qt.AlignVCenter
            spacing: 4

            Text {
                text: "vol"
                color: Theme.dim
                font.family: Theme.mono
                font.pixelSize: Theme.fontSize
            }
            Text {
                text: Sys.volume.muted ? "mute" : Sys.volume.pct + "%"
                color: Sys.volume.muted ? Theme.warn : Theme.fg
                font.family: Theme.mono
                font.pixelSize: Theme.fontSize
            }

            TapHandler {
                onTapped: volumeRunner.run(["wpctl", "set-mute", "@DEFAULT_AUDIO_SINK@", "toggle"])
            }
            WheelHandler {
                onWheel: wheel => volumeRunner.run(["wpctl", "set-volume", "@DEFAULT_AUDIO_SINK@",
                                                    wheel.angleDelta.y > 0 ? "5%+" : "5%-"])
            }
            HoverHandler { cursorShape: Qt.PointingHandCursor }
        }

        // ---- телеметрия: клик = мини-монитор процессов ----------------
        Stat {
            visible: Theme.showCpu
            Layout.alignment: Qt.AlignVCenter
            tag: "cpu"
            val: Sys.telemetry.cpu + "%"
            valColor: Sys.telemetry.cpu > 80 ? Theme.warn : Theme.fg
            onClicked: Ui.toggleSys()
        }

        Stat {
            visible: Theme.showMem
            Layout.alignment: Qt.AlignVCenter
            tag: "mem"
            val: Sys.telemetry.mem + "%"
            valColor: Sys.telemetry.mem > 85 ? Theme.warn : Theme.fg
            onClicked: Ui.toggleSys()
        }

        Stat {
            visible: Theme.showBat && Sys.telemetry.bat >= 0
            Layout.alignment: Qt.AlignVCenter
            tag: "bat"
            val: Sys.telemetry.bat + "%" + (Sys.telemetry.charging ? "⚡" : "")
            valColor: Sys.telemetry.bat < 15 && !Sys.telemetry.charging ? Theme.alert
                    : Sys.telemetry.bat < 35 && !Sys.telemetry.charging ? Theme.warn
                    : Theme.fg
        }

        // ---- системный трей -------------------------------------------
        Row {
            visible: Theme.showTray && SystemTray.items.values.length > 0
            Layout.alignment: Qt.AlignVCenter
            spacing: 5

            Repeater {
                model: SystemTray.items

                delegate: Item {
                    id: trayItem

                    required property var modelData

                    visible: modelData.status !== Status.Passive
                    implicitWidth: 16
                    implicitHeight: 16

                    IconImage {
                        anchors.centerIn: parent
                        implicitSize: 14
                        source: trayItem.modelData.icon
                    }

                    QsMenuAnchor {
                        id: trayMenu
                        menu: trayItem.modelData.menu
                        anchor.item: trayItem
                        anchor.edges: Edges.Bottom
                        anchor.gravity: Edges.Bottom
                    }

                    TapHandler {
                        acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton

                        onTapped: (eventPoint, button) => {
                            const item = trayItem.modelData
                            if (button === Qt.MiddleButton) {
                                item.secondaryActivate()
                            } else if (button === Qt.RightButton || item.onlyMenu) {
                                if (item.hasMenu)
                                    trayMenu.open()
                            } else {
                                item.activate()
                            }
                        }
                    }
                    HoverHandler { cursorShape: Qt.PointingHandCursor }
                }
            }
        }

        // ---- раскладка: клик = следующая ------------------------------
        Row {
            visible: Theme.showLayout && KbLayout.layouts.length > 0
            Layout.alignment: Qt.AlignVCenter
            spacing: 4

            Repeater {
                model: KbLayout.layouts

                delegate: Text {
                    required property var modelData
                    required property int index

                    text: modelData.toUpperCase()
                    color: index === KbLayout.index ? Theme.accent
                         : layoutHover.hovered ? Theme.muted
                         : Theme.dim
                    font.family: Theme.mono
                    font.pixelSize: Theme.fontSize - 1
                    font.bold: index === KbLayout.index
                }
            }

            Text {
                visible: KbLayout.caps
                text: "⇪"
                color: Theme.warn
                font.family: Theme.mono
                font.pixelSize: Theme.fontSize - 1
            }

            TapHandler { onTapped: KbLayout.next() }
            HoverHandler { id: layoutHover; cursorShape: Qt.PointingHandCursor }
        }

        // ---- wi-fi: клик = панель сетей -------------------------------
        Text {
            visible: Theme.showWifi
            Layout.alignment: Qt.AlignVCenter
            text: "\uf1eb"
            color: wifiHover.hovered ? Theme.fg
                 : !Net.available ? Theme.dim
                 : !Net.enabled ? Theme.dim
                 : Net.connected ? (Net.signalPct < 30 ? Theme.warn : Theme.accent)
                 : Theme.muted
            font.family: Theme.mono
            font.pixelSize: Theme.fontSize

            TapHandler { onTapped: Ui.toggleWifi() }
            HoverHandler { id: wifiHover; cursorShape: Qt.PointingHandCursor }
        }

        // ---- bluetooth: клик = панель устройств -----------------------
        Text {
            visible: Theme.showBluetooth
            Layout.alignment: Qt.AlignVCenter
            text: "\uf293"
            color: btHover.hovered ? Theme.fg
                 : !Bt.available ? Theme.dim
                 : !Bt.enabled ? Theme.dim
                 : Bt.connectedCount > 0 ? Theme.accent
                 : Theme.muted
            font.family: Theme.mono
            font.pixelSize: Theme.fontSize

            TapHandler { onTapped: Ui.toggleBt() }
            HoverHandler { id: btHover; cursorShape: Qt.PointingHandCursor }
        }

        // ---- уведомления: клик = история ------------------------------
        Row {
            visible: Theme.showNotifications
            Layout.alignment: Qt.AlignVCenter
            spacing: 3

            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: "\uf0f3"
                color: Notif.unread > 0 ? Theme.warn
                     : notifHover.hovered ? Theme.fg
                     : Theme.dim
                font.family: Theme.mono
                font.pixelSize: Theme.fontSize

                TapHandler { onTapped: Ui.toggleNotify() }
                HoverHandler { id: notifHover; cursorShape: Qt.PointingHandCursor }
            }

            Text {
                anchors.verticalCenter: parent.verticalCenter
                visible: Notif.unread > 0
                text: Notif.unread
                color: Theme.warn
                font.family: Theme.mono
                font.pixelSize: Theme.fontSize - 2
            }
        }

        Rectangle {
            Layout.alignment: Qt.AlignVCenter
            Layout.preferredWidth: 1
            Layout.preferredHeight: 13
            color: Theme.line
        }

        // ---- часы: клик = календарь ----------------------------------
        Text {
            Layout.alignment: Qt.AlignVCenter
            text: bar.clockText(clock.date)
            color: clockHover.hovered ? Theme.accent : Theme.fg
            font.family: Theme.mono
            font.pixelSize: Theme.fontSize
            font.letterSpacing: Theme.letterSpacing

            TapHandler { onTapped: Ui.toggleCalendar() }
            HoverHandler { id: clockHover; cursorShape: Qt.PointingHandCursor }
        }

        // ---- обои -----------------------------------------------------
        Text {
            visible: Theme.showWallpaper
            Layout.alignment: Qt.AlignVCenter
            text: "▦"
            color: wallpaperHover.hovered ? Theme.accent : Theme.dim
            font.family: Theme.mono
            font.pixelSize: Theme.fontSize

            TapHandler { onTapped: Ui.toggleWallpaper() }
            HoverHandler { id: wallpaperHover; cursorShape: Qt.PointingHandCursor }
        }

        // ---- питание --------------------------------------------------
        Text {
            visible: Theme.showPower
            Layout.alignment: Qt.AlignVCenter
            text: "⏻"
            color: powerHover.hovered ? Theme.alert : Theme.dim
            font.family: Theme.mono
            font.pixelSize: Theme.fontSize

            TapHandler { onTapped: Ui.togglePower() }
            HoverHandler { id: powerHover; cursorShape: Qt.PointingHandCursor }
        }

        // ---- мигающий терминальный курсор ----------------------------
        Text {
            id: cursor
            visible: Theme.blinkCursor
            Layout.alignment: Qt.AlignVCenter
            text: "█"
            color: Theme.accent
            font.family: Theme.mono
            font.pixelSize: Theme.fontSize - 1

            Timer {
                interval: 620
                running: Theme.blinkCursor
                repeat: true
                onTriggered: cursor.visible = !cursor.visible
            }
        }
    }
}
