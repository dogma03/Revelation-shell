pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Window
import QtQuick.Layouts
import QtQuick.Controls.Basic as C
import Quickshell
import Quickshell.Services.Mpris

Rectangle {
    id: face
    required property bool accepting
    required property string prompt
    property bool retryAvailable: false
    required property bool awake
    signal wakeRequested()
    signal submitted(string answer)
    signal retryRequested()
    readonly property string terminalFont: {
        const installed = Qt.fontFamilies()
        return ["Iosevka Nerd Font Mono", "Hack", "DejaVu Sans Mono"].find(name => installed.includes(name)) || "monospace"
    }
    readonly property bool here: Window.active
    readonly property color ink: "#dadbd0"
    readonly property var player: Mpris.players.values.find(p => p.isPlaying) || null
    color: "black"
    function resetField() {
        entry.clear()
        if (here) Qt.callLater(() => {
            if (!here) return
            if (!awake) saver.forceActiveFocus()
            else if (accepting) entry.forceActiveFocus()
        })
    }
    onAwakeChanged: resetField()
    onHereChanged: resetField()
    onAcceptingChanged: resetField()
    Component.onCompleted: resetField()

    Shortcut {
        sequence: "Meta+Space"
        autoRepeat: false
        enabled: face.awake && face.here
        onActivated: KbLayout.next()
    }
    SystemClock { id: clock; precision: SystemClock.Minutes }
    component Caption: Text {
        font.family: face.terminalFont
        font.pixelSize: 14
        color: face.ink
        textFormat: Text.PlainText
        elide: Text.ElideRight
    }
    component Action: C.Button {
        id: button
        focusPolicy: Qt.NoFocus
        padding: 3
        Accessible.name: text
        contentItem: Caption {
            color: "#a0b1ad"
            text: "[" + button.text + "]"
            font.underline: button.activeFocus
            opacity: button.enabled ? 1 : 0.5
        }
        background: null
    }
    ColumnLayout {
        id: terminal
        visible: face.awake
        anchors.centerIn: parent
        width: Math.min(472, face.width - 44)
        spacing: 10
        KiroshiBanner {
            Layout.alignment: Qt.AlignHCenter
            availableWidth: terminal.width
        }
        Caption { color: "#97a09a"; text: clock.date.toLocaleString(Qt.locale(), "dd.MM.yyyy  HH:mm") }
        RowLayout {
            Layout.fillWidth: true
            Caption { Layout.fillWidth: true; text: face.here ? face.prompt : "Сеанс заблокирован"; wrapMode: Text.Wrap; elide: Text.ElideNone }
            Action {
                text: KbLayout.activeCode || "Раскладка"
                Accessible.name: "Сменить раскладку · " + text
                C.ToolTip.visible: hovered
                C.ToolTip.text: "Сменить раскладку · Super + Пробел"
                onClicked: KbLayout.next()
            }
        }
        RowLayout {
            visible: face.here && face.accepting
            Layout.fillWidth: true
            Caption { color: "#99b487"; text: ">" }
            TextInput {
                id: entry
                Layout.fillWidth: true
                clip: true
                font.pixelSize: 14
                Accessible.name: face.prompt
                echoMode: TextInput.Password
                passwordCharacter: "*"
                passwordMaskDelay: 0
                inputMethodHints: Qt.ImhHiddenText | Qt.ImhSensitiveData | Qt.ImhNoPredictiveText
                font.family: face.terminalFont
                color: reveal.pressed ? "transparent" : face.ink
                onAccepted: {
                    if (face.here && face.accepting) face.submitted(text)
                    clear()
                }
                Caption {
                    anchors.fill: parent
                    verticalAlignment: Text.AlignVCenter
                    elide: Text.ElideLeft
                    visible: reveal.pressed && face.here && face.accepting
                    text: visible ? entry.text : ""
                }
            }
        }
        RowLayout {
            visible: face.here && face.accepting
            Action { id: reveal; text: "Показать"; Accessible.description: "Удерживай, чтобы увидеть введённый текст" }
            Action { text: "Войти"; onClicked: entry.accepted() }
        }
        Action {
            visible: face.here && face.retryAvailable
            text: "Повторить"
            focusPolicy: Qt.StrongFocus
            onVisibleChanged: if (visible) forceActiveFocus()
            onClicked: face.retryRequested()
        }
        ColumnLayout {
            Layout.fillWidth: true
            visible: !!face.player
            Caption { Layout.fillWidth: true; text: face.player?.trackTitle || face.player?.identity || "" }
            Caption { Layout.fillWidth: true; visible: !!text; text: face.player?.trackArtist || "" }
            RowLayout {
                Action { text: "Пред."; enabled: !!face.player?.canGoPrevious; onClicked: face.player?.previous() }
                Action { text: "Пауза"; enabled: !!face.player?.canPause; onClicked: face.player?.pause() }
                Action { text: "След."; enabled: !!face.player?.canGoNext; onClicked: face.player?.next() }
            }
        }
    }
    AsciiSaver {
        id: saver
        anchors.fill: parent
        visible: !face.awake
        focus: visible
        Keys.onPressed: event => { event.accepted = true }
        Keys.onReleased: event => {
            event.accepted = true
            if (!event.isAutoRepeat) face.wakeRequested()
        }
    }
}
