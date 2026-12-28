pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts

Rectangle {
    id: editor
    required property var controller
    readonly property var frame: controller.frame
    readonly property bool ready: !!frame && !controller.waiting && picture.status === Image.Ready
    property bool fitWidth: false
    property string selectedTool: "arrow"
    property color ink: Theme.accent
    readonly property var modes: [
        ["arrow", WidgetPrefs.label("Стрелка", "Arrow")],
        ["highlight", WidgetPrefs.label("Выделение", "Highlight")],
        ["text", WidgetPrefs.label("Текст", "Text")],
        ["crop", WidgetPrefs.label("Обрезка", "Crop")],
        ["blur", WidgetPrefs.label("Размытие", "Blur")],
        ["cover", WidgetPrefs.label("Закрасить", "Redact")]
    ]
    readonly property bool useInk: ["arrow","highlight","text"].includes(selectedTool)
    color: Qt.rgba(0,0,0,0.93)
    focus: true
    Component.onCompleted: forceActiveFocus()
    function act(op) {
        if (ready) controller.request(JSON.stringify({op}))
    }
    Keys.onPressed: event => {
        if (event.key === Qt.Key_Escape) { controller.finish(); event.accepted = true; return }
        if (!(event.modifiers & Qt.ControlModifier)) return
        if (event.key === Qt.Key_Z && frame.edits) act("undo")
        else if (event.key === Qt.Key_S) act("save")
        else if (event.key === Qt.Key_C) act("copy")
        else return
        event.accepted = true
    }
    component Caption: Text {
        font.family: Theme.mono
        font.pixelSize: 13
        textFormat: Text.PlainText
        color: Theme.fg
        verticalAlignment: Text.AlignVCenter
    }
    component Action: Rectangle {
        id: action
        required property string title
        property bool selected: false
        signal clicked()
        implicitWidth: label.implicitWidth+24
        implicitHeight: 34
        color: selected ? Theme.accent : hover.hovered ? Theme.line : Theme.surface
        border.color: selected || hover.hovered ? Theme.accent : Theme.line
        opacity: enabled ? 1 : 0.45
        Accessible.role: Accessible.Button
        Accessible.name: title
        Accessible.onPressAction: clicked()
        Caption {
            id: label
            anchors.centerIn: parent
            text: action.title
            color: action.selected ? Theme.bg : Theme.fg
        }
        HoverHandler { id: hover; cursorShape: Qt.PointingHandCursor }
        TapHandler { onTapped: action.clicked() }
    }
    ColumnLayout {
        anchors.fill: parent
        anchors.margins: 20
        spacing: 12
        RowLayout {
            Layout.fillWidth: true
            Caption {
                Layout.fillWidth: true
                elide: Text.ElideRight
                color: Theme.accent
                text: "REVELATION  //  " + (editor.frame ? editor.frame.pw+" × "+editor.frame.ph : "")
            }
            Action {
                title: WidgetPrefs.label("Отменить","Undo")
                enabled: editor.ready && editor.frame.edits > 0
                onClicked: editor.act("undo")
            }
            Action {
                title: WidgetPrefs.label("Сбросить","Reset")
                enabled: editor.ready && editor.frame.edits > 0
                onClicked: editor.act("reset")
            }
            Action {
                title: WidgetPrefs.label("Копировать","Copy")
                enabled: editor.ready
                onClicked: editor.act("copy")
            }
            Action {
                title: WidgetPrefs.label("Сохранить PNG","Save PNG")
                selected: true
                enabled: editor.ready
                onClicked: editor.act("save")
            }
            Action { title: "Esc  ×"; onClicked: editor.controller.finish() }
        }
        Flow {
            Layout.fillWidth: true
            spacing: 6
            Action {
                visible: !!editor.frame?.longShot
                objectName: "editZoom"
                selected: editor.fitWidth
                title: editor.fitWidth ? WidgetPrefs.label("Целиком","Fit all") : WidgetPrefs.label("По ширине","Fit width")
                onClicked: {
                    editor.fitWidth = !editor.fitWidth
                    space.contentY = 0
                }
            }
            Repeater {
                model: editor.modes
                Action {
                    required property var modelData
                    objectName: "edit-" + modelData[0]
                    selected: editor.selectedTool === modelData[0]
                    title: modelData[1]
                    onClicked: {
                        editor.selectedTool = modelData[0]
                        if (editor.selectedTool === "text") field.forceActiveFocus()
                        else editor.forceActiveFocus()
                    }
                }
            }
            Repeater {
                model: [Theme.accent,"#ff5c58","#ffda55","#59f3aa","#ffffff"]
                Rectangle {
                    required property var modelData
                    width: 32; height: 34
                    visible: editor.useInk
                    color: Theme.bg
                    border.color: Qt.colorEqual(editor.ink,modelData) ? Theme.fg : Theme.line
                    Rectangle { anchors.fill: parent; anchors.margins: 6; color: parent.modelData }
                    HoverHandler { cursorShape: Qt.PointingHandCursor }
                    TapHandler { onTapped: editor.ink = parent.modelData }
                }
            }
        }
        Rectangle {
            visible: editor.selectedTool === "text"
            Layout.fillWidth: true
            implicitHeight: 36
            color: Theme.surface
            border.color: field.activeFocus ? Theme.accent : Theme.line
            Caption {
                anchors.fill: parent; anchors.leftMargin: 12
                visible: !field.text
                text: WidgetPrefs.label("Введи подпись и нажми на снимок","Enter text and click the image")
                color: Theme.muted
            }
            TextInput {
                id: field
                objectName: "editCaption"
                anchors.fill: parent
                anchors.leftMargin: 10; anchors.rightMargin: 10
                verticalAlignment: TextInput.AlignVCenter
                font.family: Theme.mono; font.pixelSize: 14
                maximumLength: 160
                color: editor.ink
                selectByMouse: true
                clip: true
                selectionColor: Theme.accent
                selectedTextColor: Theme.bg
            }
        }
        Flickable {
            id: space
            objectName: "editViewport"
            Layout.fillWidth: true
            Layout.fillHeight: true
            clip: true
            interactive: editor.fitWidth && contentHeight > height
            contentWidth: width
            contentHeight: Math.max(height, picture.height)
            boundsBehavior: Flickable.StopAtBounds
            flickableDirection: Flickable.VerticalFlick
            Image {
                id: picture
                objectName: "editImage"
                x: (space.width-width)/2
                y: Math.max(0,(space.height-height)/2)
                readonly property real ratio: !editor.frame ? 0 : Math.max(0,
                    Math.min(3, space.width/editor.frame.pw, editor.fitWidth ? 3 : space.height/editor.frame.ph))
                width: editor.frame ? editor.frame.pw*ratio : 0
                height: editor.frame ? editor.frame.ph*ratio : 0
                cache: false
                source: editor.frame?.image || ""
                smooth: ratio <= 1
                clip: true
                MouseArea {
                    id: draw
                    anchors.fill: parent
                    enabled: editor.ready
                    preventStealing: true
                    cursorShape: Qt.CrossCursor
                    property point start
                    property point end
                    readonly property real deltaX: end.x-start.x
                    readonly property real deltaY: end.y-start.y
                    function limit(x,y) {
                        return Qt.point(Math.max(0,Math.min(width,x)),Math.max(0,Math.min(height,y)))
                    }
                    onPressed: event => {
                        editor.forceActiveFocus()
                        editor.controller.message = ""
                        start = limit(event.x,event.y)
                        end = start
                    }
                    onPositionChanged: event => { if (pressed) end = limit(event.x,event.y) }
                    onReleased: event => {
                        end = limit(event.x,event.y)
                        const mode = editor.selectedTool
                        if (mode === "text" && !field.text.trim()) { field.forceActiveFocus(); return }
                        if (mode !== "text" && Math.abs(deltaX)+Math.abs(deltaY) < 2) return
                        const change = {op:mode,ink:"#"+editor.ink.toString().slice(-6),
                            box:[start.x/width,start.y/height,end.x/width,end.y/height]}
                        if (mode === "text") change.text = field.text
                        editor.controller.request(JSON.stringify(change))
                    }
                }
                Rectangle {
                    visible: draw.pressed && !["text","arrow"].includes(editor.selectedTool)
                    x: Math.min(draw.start.x,draw.end.x); y: Math.min(draw.start.y,draw.end.y)
                    width: Math.abs(draw.deltaX); height: Math.abs(draw.deltaY)
                    color: editor.selectedTool === "cover" ? "#000000" : "#40000000"
                    border.width: 2
                    border.color: editor.useInk ? editor.ink : Theme.fg
                }
                Item {
                    visible: draw.pressed && editor.selectedTool === "arrow"
                    x: draw.start.x; y: draw.start.y
                    rotation: Math.atan2(draw.deltaY,draw.deltaX)*180/Math.PI
                    Rectangle {
                        id: shaft
                        y: -1.5; height: 3
                        width: Math.hypot(draw.deltaX,draw.deltaY)
                        color: editor.ink
                    }
                    Repeater {
                        model: [-28,28]
                        Rectangle {
                            required property int modelData
                            x: shaft.width-width; y: -1.5
                            width: Math.min(shaft.width/2,14); height: 3
                            transformOrigin: Item.Right
                            rotation: modelData
                            color: editor.ink
                        }
                    }
                }
            }
        }
        Caption {
            Layout.fillWidth: true
            wrapMode: Text.Wrap
            color: editor.controller.message && editor.controller.failed ? Theme.warn : Theme.muted
            text: editor.controller.message || (editor.selectedTool === "text"
                ? WidgetPrefs.label("Щёлкни в месте подписи","Click to place your text")
                : editor.selectedTool === "blur" ? WidgetPrefs.label("Для секретных данных выбери «Закрасить». Размытие может оставить детали узнаваемыми.",
                    "Use Redact for private information. Blurred details can remain recognizable.")
                : WidgetPrefs.label("Протяни мышью по снимку", "Drag on the image")) + "    Ctrl+Z  /  Ctrl+C  /  Ctrl+S"
        }
    }
}
