import QtQuick
import QtQuick.Controls.Basic as Controls
import QtQuick.Layouts
import Quickshell

// Содержимое панели питания.
ColumnLayout {
    id: root
    spacing: 4

    Runner { id: runner }
    function choose(item) {
        if (item.label === "lock") Quickshell.execDetached(item.cmd)
        Ui.closeAll()
        if (item.label !== "lock") runner.run(item.cmd)
    }

    readonly property var items: [
        { label: "lock",       hint: "Revelation",  danger: false,
          cmd: [Quickshell.shellPath("kiroshi-lock/lock")] },
        { label: "screenshot", hint: WidgetPrefs.label("область", "region"),    danger: false,
          cmd: ["bash", "-c", "mkdir -p ~/Pictures/Screenshots && f=~/Pictures/Screenshots/$(date +%F_%H-%M-%S).png && grim -g \"$(slurp)\" \"$f\" && wl-copy < \"$f\""] },
        { label: "logout",     hint: Quickshell.env("MANGO_INSTANCE_SIGNATURE") ? "MangoWM" : "Hyprland",  danger: false,
          cmd: Quickshell.env("MANGO_INSTANCE_SIGNATURE") ? ["mmsg", "dispatch", "quit"] : ["hyprctl", "dispatch", "exit"] },
        { label: "suspend",    hint: WidgetPrefs.label("ОЗУ", "ram"),       danger: false,
          cmd: ["systemctl", "suspend"] },
        { label: "reboot",     hint: "systemctl", danger: true,
          cmd: ["systemctl", "reboot"] },
        { label: "shutdown",   hint: "systemctl", danger: true,
          cmd: ["systemctl", "poweroff"] }
    ]

    RowLayout {
        Layout.fillWidth: true
        Layout.bottomMargin: 2

        Text {
            Layout.fillWidth: true
            elide: Text.ElideRight
            text: WidgetPrefs.label("СЕАНС // ПИТАНИЕ", "SESSION // POWER")
            color: Theme.accent
            font.family: Theme.mono
            font.pixelSize: Theme.fontSize
            font.letterSpacing: 2
        }
        Text {
            text: "esc"
            color: Theme.dim
            font.family: Theme.mono
            font.pixelSize: Theme.fontSize - 2
        }
    }

    Rectangle { Layout.fillWidth: true; Layout.preferredHeight: 1; color: Theme.line }

    component QuickAction: Controls.Button {
        id: quick
        Layout.fillWidth: true
        implicitHeight: 26
        leftPadding: 10
        rightPadding: 8
        contentItem: Text {
            text: quick.text
            verticalAlignment: Text.AlignVCenter
            elide: Text.ElideRight
            font.family: Theme.mono
            font.pixelSize: Theme.fontSize - 1
            color: Theme.fg
        }
        background: Rectangle {
            color: quick.hovered || quick.visualFocus ? Theme.line : "transparent"
            Rectangle {
                anchors.verticalCenter: parent.verticalCenter
                width: 2; height: 14
                color: Theme.accent
                visible: quick.hovered || quick.visualFocus
            }
        }
    }

    QuickAction {
        text: WidgetPrefs.minimalBar
            ? WidgetPrefs.label("Выключить минимализм", "Disable minimal mode")
            : WidgetPrefs.label("Включить минимализм", "Enable minimal mode")
        onClicked: WidgetPrefs.save("minimalBar", !WidgetPrefs.minimalBar)
    }
    QuickAction {
        text: WidgetPrefs.presenting
            ? WidgetPrefs.label("Показать личные данные", "Show private details")
            : WidgetPrefs.label("Режим демонстрации", "Presentation mode")
        onClicked: WidgetPrefs.save("presenting", !WidgetPrefs.presenting)
    }
    QuickAction {
        visible: IdlePause.active
        text: WidgetPrefs.label("Снять паузу · ", "Resume idle · ") + IdlePause.label
        onClicked: IdlePause.start("stop")
    }

    Loader {
        active: WidgetPrefs.asciiPower
        visible: active
        Layout.fillWidth: true
        sourceComponent: AsciiPower {
            actions: root.items
            onChosen: item => root.choose(item)
        }
    }
    Repeater {
        model: WidgetPrefs.asciiPower ? [] : root.items

        delegate: Rectangle {
            id: row
            required property var modelData

            Layout.fillWidth: true
            implicitHeight: 26
            color: rowHover.hovered ? Theme.line : "transparent"

            Rectangle {
                anchors.left: parent.left
                anchors.verticalCenter: parent.verticalCenter
                width: 2
                height: 14
                color: row.modelData.danger ? Theme.alert : Theme.accent
                opacity: rowHover.hovered ? 1 : 0
            }

            Text {
                anchors.left: parent.left
                anchors.right: hint.left
                anchors.rightMargin: 8
                anchors.leftMargin: 10
                elide: Text.ElideRight
                anchors.verticalCenter: parent.verticalCenter
                text: WidgetPrefs.language === "en" ? row.modelData.label : ({lock:"блокировка", screenshot:"снимок экрана", logout:"выйти", suspend:"сон", reboot:"перезагрузка", shutdown:"выключение"})[row.modelData.label]
                color: row.modelData.danger ? Theme.alert : Theme.fg
                font.family: Theme.mono
                font.pixelSize: Theme.fontSize - 1
            }

            Text {
                id: hint
                anchors.right: parent.right
                anchors.rightMargin: 8
                anchors.verticalCenter: parent.verticalCenter
                text: row.modelData.hint
                color: Theme.dim
                font.family: Theme.mono
                font.pixelSize: Theme.fontSize - 2
            }

            TapHandler {
                onTapped: root.choose(row.modelData)
            }
            HoverHandler { id: rowHover; cursorShape: Qt.PointingHandCursor }
        }
    }
}
