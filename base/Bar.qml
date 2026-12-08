import QtQuick
import QtQuick.Layouts
import QtQuick.Controls.Basic as C
import Quickshell
import Quickshell.Io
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

    LazyLoader {
        active: Sys.media.active && Ui.mediaScreen === bar.modelData
        MediaPanel { origin: bar.modelData; titleX: Ui.mediaX }
    }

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
        height: Theme.edgeWidth
        color: Theme.line
        visible: Theme.barPosition === "top"
        anchors.bottom: parent.bottom
    }
    Rectangle {
        anchors.left: parent.left
        anchors.right: parent.right
        height: Theme.edgeWidth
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
        MangoTagRow {
            visible: MangoTags.enabled
            Layout.alignment: Qt.AlignVCenter
            Layout.maximumWidth: 500
            tags: MangoTags.forOutput(bar.screen?.name || "")
        }
        Row {
            visible: !MangoTags.enabled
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

        // ---- сейчас играет (MPRIS) --------------------------------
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
                font.pixelSize: Sys.media.playing ? Math.round((Theme.fontSize - 1) * 0.75) : Theme.fontSize - 1
                height: Math.max(implicitHeight, Theme.fontSize + 2)
                verticalAlignment: Text.AlignVCenter
                TapHandler { onTapped: { if (Sys.media.player?.canTogglePlaying) Sys.media.player.togglePlaying() } }
                HoverHandler { cursorShape: Qt.PointingHandCursor }
            }
            Text {
                id: trackLabel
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
                TapHandler {
                    onTapped: {
                        Ui.closeAll()
                        Ui.mediaX = trackLabel.mapToItem(null, 0, 0).x
                        Ui.mediaScreen = bar.modelData
                    }
                }
                HoverHandler { cursorShape: Qt.PointingHandCursor }
            }
            WheelHandler {
                onWheel: wheel => {
                    const player = Sys.media.player
                    if (wheel.angleDelta.y > 0 && player?.canGoPrevious) player.previous()
                    if (wheel.angleDelta.y < 0 && player?.canGoNext) player.next()
                }
            }
        }

        // Регулятор звука принимает прокрутку на всей высоте бара.
        Item {
            visible: Theme.showVolume && Sys.volume.pct >= 0
            Layout.fillHeight: true
            implicitWidth: volumeLabel.implicitWidth + 8
            Row {
                id: volumeLabel
                anchors.centerIn: parent
                spacing: 4
                Text {
                    text: Sys.volume.muted ? "mute" : "vol"
                    color: Sys.volume.muted ? Theme.warn : Theme.dim
                    font.family: Theme.mono
                    font.pixelSize: Theme.fontSize
                }
                Text {
                    text: Sys.volume.pct + "%"
                    color: Theme.fg
                    font.family: Theme.mono
                    font.pixelSize: Theme.fontSize
                }
            }
            VolumeInput {
                anchors.fill: parent
                onAction: command => Sys.volume.act([command])
                onOpenMenu: Ui.toggleAudio(bar.screen)
            }
        }

        Text {
            visible: Theme.showVolume && Sys.volume.microphone !== null
            text: Sys.volume.microphone ? "mic off" : "mic"
            color: Sys.volume.microphone ? Theme.warn : Theme.muted
            font.family: Theme.mono
            font.pixelSize: Theme.fontSize
            TapHandler { onTapped: Sys.volume.act(["mic"]) }
            HoverHandler { cursorShape: Qt.PointingHandCursor }
        }

        // ---- телеметрия: клик = мини-монитор процессов ----------------
        Stat {
            visible: Theme.showCpu
            Layout.alignment: Qt.AlignVCenter
            tag: "cpu"
            val: Sys.telemetry.cpu + "%"
            valColor: Sys.telemetry.cpu > 80 ? Theme.warn : Theme.fg
            onClicked: Ui.toggleSys(bar.screen)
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
            onClicked: Ui.toggleBattery(bar.screen)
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

                    Process {
                        id: closeTrayProcess
                        command: [Quickshell.shellPath("kiroshi-tray-close"), trayItem.modelData.id]
                        stderr: SplitParser { onRead: line => console.warn("Kiroshi tray:", line) }
                        onExited: code => {
                            if (code !== 0) console.warn("Kiroshi tray: не удалось закрыть процесс")
                        }
                    }

                    PopupWindow {
                        id: trayContext
                        anchor.item: trayItem
                        anchor.edges: Theme.barPosition === "top" ? Edges.Bottom : Edges.Top
                        anchor.gravity: anchor.edges
                        visible: false
                        grabFocus: true
                        readonly property var muteKeys: Notif.muteKeys(trayItem.modelData.id, trayItem.modelData.title)
                        readonly property bool muted: muteKeys.some(k => Notif.rules.modeFor(k) === "history")
                        implicitWidth: Math.ceil(Math.max(closeProcessItem.implicitWidth, muteItem.implicitWidth)) + 2
                        implicitHeight: 63
                        color: Theme.line

                        TrayAction {
                            id: muteItem
                            onDismissMenu: trayContext.visible = false
                            y: 1
                            focus: true
                            text: trayContext.muted ? "Включить уведомления" : "Заглушить уведомления"
                            enabled: trayContext.muteKeys.length > 0
                            onClicked: {
                                const mode = trayContext.muted ? "sound" : "history"
                                for (const key of trayContext.muteKeys) Notif.rules.setMode(key, mode)
                                trayContext.visible = false
                            }
                        }
                        TrayAction {
                            id: closeProcessItem
                            onDismissMenu: trayContext.visible = false
                            y: 32
                            text: closeTrayProcess.running ? "Закрывается…" : "Закрыть процесс"
                            enabled: !closeTrayProcess.running
                            onClicked: {
                                trayContext.visible = false
                                closeTrayProcess.running = true
                            }
                        }
                    }

                    TapHandler {
                        acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton

                        onTapped: (eventPoint, button) => {
                            const item = trayItem.modelData
                            if (button === Qt.MiddleButton) {
                                item.secondaryActivate()
                            } else if (button === Qt.RightButton || item.onlyMenu) {
                                if (button === Qt.RightButton)
                                    trayContext.visible = true
                                else if (item.hasMenu)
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

            TapHandler { onTapped: Ui.toggleWifi(bar.screen) }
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

            TapHandler { onTapped: Ui.toggleBt(bar.screen) }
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

                TapHandler { onTapped: Ui.toggleNotify(bar.screen) }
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

            TapHandler { onTapped: Ui.toggleCalendar(bar.screen) }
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

            TapHandler { onTapped: Ui.toggleWallpaper(bar.screen) }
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

            TapHandler { onTapped: Ui.togglePower(bar.screen) }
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
