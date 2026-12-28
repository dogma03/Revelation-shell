pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts

// This rectangle is the entire pointer input region of the overlay.
Rectangle {
    id: strip
    objectName: "scrollStrip"
    required property var controller
    readonly property var frame: controller.frame
    readonly property real selectionTop: frame.y - (controller.output?.y || 0)
    readonly property bool below: selectionTop < height+8 && selectionTop+frame.h <= controller.height-height-8
    readonly property int covered: below ? 0 : Math.max(0, Math.ceil(y + height + 2 - selectionTop))
    readonly property bool trouble: controller.halted || ["overlap","back"].includes(frame.status)
    width: Math.max(1,Math.min(760,controller.width-12))
    height: 42
    x: Math.floor((controller.width-width)/2)
    y: below ? controller.height-height-5 : 5
    color: Theme.surface
    border.color: trouble ? Theme.warn : Theme.accent
    clip: true

    component Caption: Text {
        font.family: Theme.mono
        font.pixelSize: 12
        color: Theme.fg
        textFormat: Text.PlainText
        verticalAlignment: Text.AlignVCenter
    }
    component Button: Rectangle {
        id: btn
        required property string title
        property bool primary: false
        signal clicked()
        implicitHeight: 30
        implicitWidth: label.implicitWidth+20
        enabled: !strip.controller.finalizing
        color: primary ? Theme.accent : hover.hovered ? Theme.line : Theme.bg
        border.color: primary ? Theme.accent : Theme.line
        Accessible.role: Accessible.Button
        Accessible.name: title
        Accessible.onPressAction: clicked()
        Caption {
            id: label
            anchors.centerIn: parent
            color: btn.primary ? Theme.bg : Theme.fg
            text: btn.title
        }
        HoverHandler { id: hover; cursorShape: Qt.PointingHandCursor }
        TapHandler { onTapped: btn.clicked() }
    }
    RowLayout {
        anchors.fill: parent
        anchors.margins: 6
        spacing: 9
        Caption {
            Layout.leftMargin: 5
            color: strip.trouble ? Theme.warn : Theme.accent
            text: strip.frame.count + "×  " + strip.frame.ph + WidgetPrefs.label(" пкс", " px")
        }
        Caption {
            objectName: "scrollStatus"
            Layout.fillWidth: true
            elide: Text.ElideRight
            text: {
                if (strip.controller.finalizing) return WidgetPrefs.label("Открываю редактор…","Opening editor…")
                switch (strip.frame.status) {
                case "overlap": return WidgetPrefs.label("Нет совпадения. Вернись немного вверх.", "No overlap. Scroll back up a little.")
                case "back": return WidgetPrefs.label("Вернись к нижней части страницы.", "Scroll back down to continue.")
                case "limit": return WidgetPrefs.label("Достигнут лимит. Нажми «Готово».", "Size limit reached. Press Done.")
                case "changed": return WidgetPrefs.label("Размер изменился. Доступна собранная часть.", "Size changed. Earlier frames are available.")
                case "failed": return WidgetPrefs.label("Захват прерван. Доступна собранная часть.", "Capture stopped. Earlier frames are available.")
                default: return WidgetPrefs.label("Медленно прокручивай вниз колёсиком или тачпадом", "Scroll down slowly with the wheel or touchpad")
                }
            }
        }
        Button {
            objectName: "scrollDone"
            primary: true
            title: WidgetPrefs.label("Готово ↵","Done ↵")
            onClicked: strip.controller.stepScroll(true)
        }
        Button {
            objectName: "scrollCancel"
            title: WidgetPrefs.label("Отмена · Esc","Cancel · Esc")
            onClicked: strip.controller.finish()
        }
    }
}
