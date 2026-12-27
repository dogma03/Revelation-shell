pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Services.Greetd

ShellRoot {
    FloatingWindow {
        id: loginWindow
        readonly property bool preview: Quickshell.env("KIROSHI_GREETER_PREVIEW") === "1"
        readonly property color ink: "#e7e9ed"
        readonly property color faint: "#a4a8b2"
        readonly property string mono: "JetBrainsMono Nerd Font Mono"
        property int sessionIndex: -1
        property var accounts: []
        property var sessions: []
        property var targetSession: null
        property bool waiting: false
        property bool needsReply: false
        property bool echoReply: false
        property string message: ""
        property bool isError: false
        title: preview ? "Revelation · предпросмотр входа" : "Revelation"
        implicitWidth: 820
        implicitHeight: 540
        visible: true
        color: "#0c0d10"

        function reset(text, error) {
            reply.clear()
            needsReply = false
            waiting = false
            targetSession = null
            message = text
            isError = error
            Qt.callLater(() => user.forceActiveFocus())
        }
        function submit() {
            if (needsReply) {
                if (preview) { reset("Демонстрация завершена", false); return }
                needsReply = false
                Greetd.respond(reply.text)
                reply.clear()
            } else if (!waiting && user.text.trim() && sessionIndex >= 0) {
                message = ""
                isError = false
                targetSession = sessions[sessionIndex]
                waiting = true
                if (preview) {
                    message = "Демонстрация запроса пароля"
                    needsReply = true
                    commands.forceActiveFocus()
                } else if (Greetd.available) {
                    Greetd.createSession(user.text.trim())
                } else reset("Нет соединения с greetd", true)
            }
        }
        Connections {
            target: loginWindow.preview ? null : Greetd
            function onAuthMessage(message, error, responseRequired, echoResponse) {
                loginWindow.message = message
                loginWindow.isError = error
                loginWindow.echoReply = echoResponse
                reply.clear()
                loginWindow.needsReply = responseRequired
                if (responseRequired) Qt.callLater(() => reply.forceActiveFocus())
            }
            function onReadyToLaunch() {
                const s = loginWindow.targetSession
                if (!s) { Greetd.cancelSession(); return }
                Greetd.launch(s.argv, ["XDG_SESSION_TYPE=wayland", "XDG_CURRENT_DESKTOP=" + s.desktop,
                                      "XDG_SESSION_DESKTOP=" + s.id])
            }
            function onAuthFailure(message) { loginWindow.reset(message || "Не удалось войти", true) }
            function onError(error) { loginWindow.reset(error, true) }
        }
        Process {
            command: ["/usr/bin/getent", "passwd"]
            running: true
            stdout: StdioCollector {
                onStreamFinished: {
                    loginWindow.accounts = text.trim().split("\n").map(s => s.split(":"))
                        .filter(f => Number(f[2]) >= 1000 && Number(f[2]) < 65534 && f[6] && !/(nologin|false)$/.test(f[6]))
                        .map(f => f[0]).sort()
                    if (!user.text && loginWindow.accounts.length) user.text = loginWindow.accounts[0]
                }
            }
        }
        Process {
            command: ["/usr/bin/python3", Quickshell.shellPath("sessions.py")]
            running: true
            stdout: StdioCollector {
                onStreamFinished: {
                    try { loginWindow.sessions = JSON.parse(text) } catch (e) { loginWindow.sessions = [] }
                    loginWindow.sessionIndex = loginWindow.sessions.length ? 0 : -1
                    if (!loginWindow.sessions.length) loginWindow.reset("Нет доступных Wayland-сеансов", true)
                }
            }
        }
        SystemClock { id: clock; precision: SystemClock.Minutes }
        function cycleUser(step) {
            if (waiting || !accounts.length) return
            const index = accounts.indexOf(user.text)
            user.text = accounts[index < 0 ? 0 : (index + step + accounts.length) % accounts.length]
            user.forceActiveFocus()
        }
        function cycleSession(step) {
            if (waiting || !sessions.length) return
            sessionIndex = (sessionIndex + step + sessions.length) % sessions.length
            session.forceActiveFocus()
        }
        function cancel() {
            if (!waiting) return
            if (!preview) Greetd.cancelSession()
            reset("", false)
        }

        component Glyph: Text {
            color: loginWindow.ink
            font.family: loginWindow.mono
            font.pixelSize: 16
            textFormat: Text.PlainText
            verticalAlignment: Text.AlignVCenter
        }
        component Prompt: TextInput {
            Layout.fillWidth: true
            activeFocusOnTab: true
            clip: true
            color: loginWindow.ink
            selectionColor: loginWindow.ink
            selectedTextColor: loginWindow.color
            font.family: loginWindow.mono
            font.pixelSize: 17
            passwordMaskDelay: 0
            passwordCharacter: "*"
            onAccepted: loginWindow.submit()
        }
        component Link: Glyph {
            signal activate()
            color: hover.hovered || activeFocus ? loginWindow.ink : loginWindow.faint
            font.underline: hover.hovered || activeFocus
            HoverHandler { id: hover; cursorShape: Qt.PointingHandCursor }
            id: commandLink
            TapHandler { onTapped: commandLink.activate() }
        }
        component Tag: Glyph {
            required property bool selected
            Layout.preferredWidth: 174
            font.bold: true
            color: selected ? loginWindow.ink : loginWindow.faint
        }

        Rectangle {
            id: page
            color: loginWindow.color
            anchors.centerIn: parent
            width: 624
            height: layout.implicitHeight
            scale: Math.min(1.45, (parent.width - 40) / width, (parent.height - 36) / height)
            Keys.onEscapePressed: loginWindow.cancel()
            ColumnLayout {
                id: layout
                width: parent.width
                spacing: 12
                RowLayout {
                    Layout.fillWidth: true
                    Glyph {
                        text: loginWindow.preview ? "REVELATION  /  ПРЕДПРОСМОТР" : Qt.formatDate(clock.date, "dd.MM.yyyy")
                        font.pixelSize: 14
                    }
                    Item { Layout.fillWidth: true }
                    Loader {
                        active: Quickshell.env("KIROSHI_GREETER_MARK") !== "0"
                        visible: active
                        sourceComponent: MachineMark {
                            cell: 9
                            color: loginWindow.faint
                        }
                    }
                    Item { Layout.fillWidth: true }
                    Glyph { text: Qt.formatTime(clock.date, "HH:mm"); font.bold: true }
                }
                Glyph {
                    id: wordmark
                    Layout.alignment: Qt.AlignHCenter
                    font.pixelSize: 15
                    lineHeightMode: Text.FixedHeight
                    lineHeight: 9
                    Accessible.name: "REVELATION"
                    text: [
                        "▄████▄ ▄█████ ▄▄   ▄▄ ▄█████ ▄▄     ▄██▄  ██████ ████ ▄████▄ ▄▄   ▄▄",
                        "██  ██ ██     ██   ██ ██     ██    ▄█▀▀█▄ ▀▀██▀▀  ██  ██  ██ ██▄  ██",
                        "██ ▄██ ██     ██   ██ ██     ██    ██  ██   ██    ██  ██  ██ ███▄ ██",
                        "████▀  █████  ██   ██ █████  ██    ██████   ██    ██  ██  ██ ██▀█▄██",
                        "██ ██▄ ██     ▀█▄ ▄█▀ ██     ██    ██  ██   ██    ██  ██  ██ ██ ▀███",
                        "██  ██ ██      ▀█▄█▀  ██     ██    ██  ██   ██    ██  ██  ██ ██  ▀██",
                        "▓█  ██ ▀█████   ▀█▀   ▀█████ ▀████ ██  ██   ██   ████ ▀████▀ ██   ██",
                        "▒▓  ▀▓  ▀▀▀      ▒     ▀▀▀    ▀▀   ▓▒  ▓▒   ▓▒    ▒░   ▀▀▀▀  ▓▒   ▓▒",
                        "░▒   ░   ░       ░      ░      ░   ▒░  ░░   ░░    ░      ░   ▒░   ░░"
                    ].join("\n")
                }
                Glyph {
                    text: "▀".repeat(79)
                    font.pixelSize: 13
                    color: loginWindow.ink
                }
                RowLayout {
                    Layout.fillWidth: true
                    Tag { selected: user.activeFocus; text: (selected ? "█ " : "░ ") + "ПОЛЬЗОВАТЕЛЬ" }
                    Prompt {
                        id: user
                        enabled: !loginWindow.waiting
                        Accessible.name: "Пользователь"
                        Component.onCompleted: forceActiveFocus()
                        Keys.onUpPressed: loginWindow.cycleUser(-1)
                        Keys.onDownPressed: loginWindow.cycleUser(1)
                    }
                    Link { visible: !loginWindow.waiting && loginWindow.accounts.length > 1; text: "‹  "; onActivate: loginWindow.cycleUser(-1) }
                    Link { visible: !loginWindow.waiting && loginWindow.accounts.length > 1; text: "  ›"; onActivate: loginWindow.cycleUser(1) }
                }
                RowLayout {
                    Layout.fillWidth: true
                    Tag { selected: session.activeFocus; text: (selected ? "█ " : "░ ") + "СЕАНС" }
                    Glyph {
                        id: session
                        Layout.fillWidth: true
                        activeFocusOnTab: true
                        enabled: !loginWindow.waiting
                        text: loginWindow.sessions[loginWindow.sessionIndex]?.name || "—"
                        elide: Text.ElideRight
                        Keys.onLeftPressed: loginWindow.cycleSession(-1)
                        Keys.onRightPressed: loginWindow.cycleSession(1)
                        Keys.onReturnPressed: loginWindow.submit()
                        Keys.onEnterPressed: loginWindow.submit()
                        TapHandler { onTapped: loginWindow.cycleSession(1) }
                    }
                    Link { visible: !loginWindow.waiting && loginWindow.sessions.length > 1; text: "‹  "; onActivate: loginWindow.cycleSession(-1) }
                    Link { visible: !loginWindow.waiting && loginWindow.sessions.length > 1; text: "  ›"; onActivate: loginWindow.cycleSession(1) }
                }
                Glyph {
                    Layout.fillWidth: true
                    visible: !!text && (loginWindow.isError || !loginWindow.needsReply
                        || !/^(password|пароль)\s*:?\s*$/i.test(text.trim()))
                    wrapMode: Text.Wrap
                    text: loginWindow.message
                    color: loginWindow.isError ? "#ff909a" : loginWindow.faint
                }
                RowLayout {
                    Layout.fillWidth: true
                    visible: loginWindow.needsReply && !loginWindow.preview
                    Tag { selected: reply.activeFocus; text: "█ " + (loginWindow.echoReply ? "ОТВЕТ" : "ПАРОЛЬ") }
                    Prompt {
                        id: reply
                        echoMode: loginWindow.echoReply ? TextInput.Normal : TextInput.Password
                        inputMethodHints: Qt.ImhNoPredictiveText | Qt.ImhSensitiveData
                    }
                }
                Glyph { text: "─".repeat(79); font.pixelSize: 13; color: loginWindow.faint }
                RowLayout {
                    id: commands
                    Layout.fillWidth: true
                    Keys.onReturnPressed: loginWindow.submit()
                    Keys.onEnterPressed: loginWindow.submit()
                    Link {
                        enabled: loginWindow.needsReply || (!loginWindow.waiting && !!user.text.trim() && loginWindow.sessionIndex >= 0)
                        font.bold: true
                        text: loginWindow.needsReply ? "▓▒ ENTER  Подтвердить" : "▓▒ ENTER  Войти"
                        onActivate: loginWindow.submit()
                    }
                    Link {
                        visible: loginWindow.waiting
                        text: "  ESC  Отмена"
                        onActivate: loginWindow.cancel()
                    }
                    Item { Layout.fillWidth: true }
                    Glyph { text: loginWindow.preview ? "TAB  /  ↑↓  /  ←→" : "US / RU   Super + Пробел"; font.pixelSize: 13 }
                }
            }
        }
    }
}
