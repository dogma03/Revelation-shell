pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import QtQuick.Controls.Basic as C
import Quickshell
import Quickshell.Io
import Quickshell.Services.Greetd

ShellRoot {
    FloatingWindow {
        id: loginWindow
        readonly property bool preview: Quickshell.env("KIROSHI_GREETER_PREVIEW") === "1"
        readonly property color accent: "#77d9cf"
        readonly property color ink: "#d8e6eb"
        readonly property color faint: "#91a5b3"
        readonly property color fieldText: "#f1f5f8"
        readonly property color fieldBase: "#101d29"
        readonly property color edge: "#304657"
        property var accounts: []
        property var sessions: []
        property var targetSession: null
        property bool waiting: false
        property bool needsReply: false
        property bool echoReply: false
        property string message: ""
        property bool isError: false
        readonly property Palette controlColors: Palette {
            window: "#142630"; windowText: loginWindow.ink; base: "#0c1822"; text: loginWindow.ink
            button: "#142630"; buttonText: loginWindow.ink; highlight: loginWindow.accent
            dark: loginWindow.faint; highlightedText: "#09111a"; placeholderText: loginWindow.faint
        }
        title: preview ? "Kiroshi · предпросмотр входа" : "Kiroshi"
        implicitWidth: 820
        implicitHeight: 540
        visible: true
        color: "#09111a"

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
            } else if (!waiting && user.editText.trim() && session.currentIndex >= 0) {
                message = ""
                isError = false
                targetSession = sessions[session.currentIndex]
                waiting = true
                if (preview) {
                    message = "Демонстрация запроса пароля"
                    needsReply = true
                    submitButton.forceActiveFocus()
                } else if (Greetd.available) {
                    Greetd.createSession(user.editText.trim())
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
                    if (!user.editText && loginWindow.accounts.length) user.currentIndex = 0
                }
            }
        }
        Process {
            command: ["/usr/bin/python3", Quickshell.shellPath("sessions.py")]
            running: true
            stdout: StdioCollector {
                onStreamFinished: {
                    try { loginWindow.sessions = JSON.parse(text) } catch (e) { loginWindow.sessions = [] }
                    session.currentIndex = loginWindow.sessions.length ? 0 : -1
                    if (!loginWindow.sessions.length) loginWindow.reset("Нет доступных Wayland-сеансов", true)
                }
            }
        }
        SystemClock { id: clock; precision: SystemClock.Minutes }
        Rectangle {
            anchors { left: parent.left; right: parent.right; top: parent.top }
            height: 3
            color: loginWindow.accent
        }
        ColumnLayout {
            anchors.centerIn: parent
            width: Math.min(390, parent.width - 36)
            spacing: 9
            Label {
                Layout.alignment: Qt.AlignHCenter
                visible: loginWindow.height >= 480
                color: loginWindow.accent
                font.pixelSize: 15
                text: "      .--------.      \n  .--'   [::]   '--.  \n  '---.________.---'  "
            }
            RowLayout {
                Layout.fillWidth: true
                Label { text: "> KIROSHI_"; font.pixelSize: 27; font.bold: true; color: loginWindow.accent }
                Item { Layout.fillWidth: true }
                Label { text: Qt.formatTime(clock.date, "HH:mm"); font.pixelSize: 18 }
            }
            Label { text: "+---[ tty / login ]----------------+"; color: loginWindow.accent }
            Label { text: loginWindow.preview ? "ПРЕДПРОСМОТР ВХОДА" : "ВХОД В СИСТЕМУ"; color: loginWindow.faint }
            Label {
                visible: !loginWindow.preview
                text: "US / RU   ·   Super + Пробел"
                color: loginWindow.faint
            }
            Label { text: "$ пользователь" }
            LoginChoice {
                id: user
                Layout.fillWidth: true
                editable: true
                enabled: !loginWindow.waiting
                model: loginWindow.accounts
                font.family: "monospace"
                Component.onCompleted: forceActiveFocus()
            }
            Label { text: "$ сеанс" }
            LoginChoice {
                id: session
                Layout.fillWidth: true
                enabled: !loginWindow.waiting
                model: loginWindow.sessions
                textRole: "name"
                font.family: "monospace"
            }
            Label {
                Layout.fillWidth: true
                visible: !!text
                text: loginWindow.message
                color: loginWindow.isError ? "#ff8890" : loginWindow.faint
                wrapMode: Text.Wrap
            }
            LoginField {
                id: reply
                Layout.fillWidth: true
                visible: loginWindow.needsReply && !loginWindow.preview
                echoMode: loginWindow.echoReply ? TextInput.Normal : TextInput.Password
                inputMethodHints: Qt.ImhNoPredictiveText | Qt.ImhSensitiveData
                onAccepted: loginWindow.submit()
            }
            RowLayout {
                Layout.fillWidth: true
                C.Button {
                    palette: loginWindow.controlColors
                    id: submitButton
                    Layout.fillWidth: true
                    enabled: loginWindow.needsReply || (!loginWindow.waiting && !!user.editText.trim() && session.currentIndex >= 0)
                    text: loginWindow.needsReply ? (loginWindow.preview ? "Завершить демонстрацию" : "Подтвердить") : "Войти"
                    onClicked: loginWindow.submit()
                    contentItem: Label { text: submitButton.text; horizontalAlignment: Text.AlignHCenter }
                    background: Rectangle {
                        implicitHeight: 36
                        color: submitButton.down ? loginWindow.edge : "#142630"
                        border.color: submitButton.enabled ? loginWindow.accent : loginWindow.edge
                    }
                }
                C.Button {
                    palette: loginWindow.controlColors
                    visible: loginWindow.waiting
                    text: "Отмена"
                    onClicked: {
                        if (!loginWindow.preview) Greetd.cancelSession()
                        loginWindow.reset("", false)
                    }
                }
            }
        }
        component LoginField: C.TextField {
            id: field
            color: enabled ? loginWindow.fieldText : loginWindow.faint
            selectionColor: loginWindow.accent
            selectedTextColor: loginWindow.fieldBase
            placeholderTextColor: loginWindow.faint
            font.family: "monospace"
            background: Rectangle {
                implicitHeight: 38
                color: loginWindow.fieldBase
                border.color: field.activeFocus ? loginWindow.accent : loginWindow.edge
            }
        }
        component LoginChoice: C.ComboBox {
            id: choice
            palette: loginWindow.controlColors
            contentItem: LoginField {
                text: choice.editable ? choice.editText : choice.displayText
                readOnly: !choice.editable || choice.down
                enabled: choice.editable
                color: choice.enabled ? loginWindow.fieldText : loginWindow.faint
                selectByMouse: choice.selectTextByMouse
                inputMethodHints: choice.inputMethodHints
                background: null
            }
            background: Rectangle {
                implicitHeight: 38
                color: loginWindow.fieldBase
                border.color: choice.activeFocus ? loginWindow.accent : loginWindow.edge
            }
            delegate: C.ItemDelegate {
                id: option
                required property int index
                width: ListView.view.width
                highlighted: index === choice.highlightedIndex
                contentItem: Label {
                    text: choice.textAt(option.index)
                    color: option.highlighted ? loginWindow.fieldBase : loginWindow.fieldText
                }
                background: Rectangle {
                    color: option.highlighted ? loginWindow.accent : loginWindow.fieldBase
                }
            }
        }
        component Label: Text {
            color: loginWindow.ink
            font.family: "monospace"
            font.pixelSize: 14
            textFormat: Text.PlainText
            verticalAlignment: Text.AlignVCenter
        }
    }
}
