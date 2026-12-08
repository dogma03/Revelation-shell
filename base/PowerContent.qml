import QtQuick
import QtQuick.Layouts
import Quickshell

// Содержимое панели питания.
ColumnLayout {
    id: root
    spacing: 4

    Runner { id: runner }

    readonly property var items: [
        { label: "lock",       hint: "Kiroshi",  danger: false,
          cmd: [Quickshell.shellPath("kiroshi-lock/lock")] },
        { label: "screenshot", hint: "region",    danger: false,
          cmd: ["bash", "-c", "mkdir -p ~/Pictures/Screenshots && f=~/Pictures/Screenshots/$(date +%F_%H-%M-%S).png && grim -g \"$(slurp)\" \"$f\" && wl-copy < \"$f\""] },
        { label: "logout",     hint: Quickshell.env("MANGO_INSTANCE_SIGNATURE") ? "MangoWM" : "Hyprland",  danger: false,
          cmd: Quickshell.env("MANGO_INSTANCE_SIGNATURE") ? ["mmsg", "dispatch", "quit"] : ["hyprctl", "dispatch", "exit"] },
        { label: "suspend",    hint: "ram",       danger: false,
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
            text: "SESSION // POWER"
            color: Theme.accent
            font.family: Theme.mono
            font.pixelSize: Theme.fontSize
            font.letterSpacing: 2
        }
        Item { Layout.fillWidth: true }
        Text {
            text: "esc"
            color: Theme.dim
            font.family: Theme.mono
            font.pixelSize: Theme.fontSize - 2
        }
    }

    Rectangle { Layout.fillWidth: true; Layout.preferredHeight: 1; color: Theme.line }

    Repeater {
        model: root.items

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
                anchors.leftMargin: 10
                anchors.verticalCenter: parent.verticalCenter
                text: row.modelData.label
                color: row.modelData.danger ? Theme.alert : Theme.fg
                font.family: Theme.mono
                font.pixelSize: Theme.fontSize - 1
            }

            Text {
                anchors.right: parent.right
                anchors.rightMargin: 8
                anchors.verticalCenter: parent.verticalCenter
                text: row.modelData.hint
                color: Theme.dim
                font.family: Theme.mono
                font.pixelSize: Theme.fontSize - 2
            }

            TapHandler {
                onTapped: {
                    const item = row.modelData
                    if (item.label === "lock") Quickshell.execDetached(item.cmd)
                    Ui.closeAll()
                    if (item.label !== "lock") runner.run(item.cmd)
                }
            }
            HoverHandler { id: rowHover; cursorShape: Qt.PointingHandCursor }
        }
    }
}
