import QtQuick
import QtQuick.Controls.Basic as Controls

Controls.ComboBox {
    id: selector
    required property string widthSample
    implicitWidth: presetMeasure.width + leftPadding + rightPadding
    TextMetrics { id: presetMeasure; font: selector.font; text: selector.widthSample }
    font.family: Theme.mono
    font.pixelSize: Theme.fontSize - 1
    leftPadding: 9
    rightPadding: 24
    verticalPadding: 0
    hoverEnabled: true
    background: Rectangle {
        implicitHeight: 22
        radius: Theme.radius
        color: selector.hovered ? Theme.line : "transparent"
        border.color: selector.visualFocus ? Theme.accent : Theme.line
    }
    contentItem: Text {
        font.family: Theme.mono
        font.pixelSize: Theme.fontSize - 1
        verticalAlignment: Text.AlignVCenter
        elide: Text.ElideRight
        textFormat: Text.PlainText
        text: selector.displayText
        color: selector.hovered ? Theme.fg : Theme.muted
    }
    indicator: Text {
        font.family: Theme.mono
        font.pixelSize: Theme.fontSize - 1
        verticalAlignment: Text.AlignVCenter
        elide: Text.ElideRight
        textFormat: Text.PlainText
        x: selector.width - width - 8
        anchors.verticalCenter: parent.verticalCenter
        text: selector.popup.visible ? "▴" : "▾"
        color: selector.popup.visible ? Theme.accent : Theme.muted
    }
    delegate: Controls.ItemDelegate {
        id: option
        required property int index
        required property string modelData
        width: ListView.view.width
        height: 23
        horizontalPadding: 8
        verticalPadding: 0
        highlighted: selector.highlightedIndex === index
        background: Rectangle { color: option.highlighted ? Theme.line : "transparent" }
        contentItem: Text {
            font.family: Theme.mono
            font.pixelSize: Theme.fontSize - 1
            verticalAlignment: Text.AlignVCenter
            elide: Text.ElideRight
            textFormat: Text.PlainText
            text: option.modelData
            color: option.index === selector.currentIndex ? Theme.accent : Theme.fg
        }
    }
    popup: Controls.Popup {
        y: selector.height + 2
        width: selector.width
        padding: 1
        implicitHeight: presetList.contentHeight + 2
        background: Rectangle { color: Theme.surface; border.color: Theme.line; radius: Theme.radius }
        contentItem: ListView {
            id: presetList
            clip: true
            implicitHeight: contentHeight
            model: selector.popup.visible ? selector.delegateModel : null
            currentIndex: selector.highlightedIndex
        }
    }
}
