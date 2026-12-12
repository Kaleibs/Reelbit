import QtQuick
import QtQuick.Controls.Basic
import "."

AbstractButton {
    id: b
    property string glyph: ""
    property bool filledGlyph: false
    property string keyHint: ""
    property bool primary: false
    property bool flat: false
    property bool selected: false
    property color ink: primary ? Theme.ink : selected ? Theme.text : flat && !hovered ? Theme.muted : Theme.text
    implicitHeight: 32
    implicitWidth: text || keyHint ? line.implicitWidth + 24 : 32
    opacity: enabled ? 1 : 0.4
    hoverEnabled: true
    focusPolicy: Qt.StrongFocus
    Accessible.name: text
    background: Rectangle {
        radius: Theme.radius
        color: b.primary ? (b.down ? Qt.darker(Theme.paper, 1.12) : b.hovered ? Qt.lighter(Theme.paper, 1.1) : Theme.paper) : b.down ? Theme.lift : b.selected || b.hovered ? Theme.hover : b.flat ? "transparent" : Theme.raised
        border.width: b.visualFocus ? 2 : 0
        border.color: Theme.marker
    }
    contentItem: Item {
        Row {
            id: line
            anchors.centerIn: parent
            spacing: 8
            Icon {
                visible: !!b.glyph
                name: b.glyph
                filled: b.filledGlyph
                color: b.ink
                size: 17
                anchors.verticalCenter: parent.verticalCenter
            }
            Labelx {
                visible: !!b.text
                text: b.text
                color: b.ink
                font.pixelSize: 13
                font.weight: Font.Medium
                anchors.verticalCenter: parent.verticalCenter
            }
            Row {
                visible: !!b.keyHint
                spacing: 3
                anchors.verticalCenter: parent.verticalCenter
                Repeater {
                    model: b.keyHint ? b.keyHint.split(" + ") : []
                    Keycap {
                        required property string modelData
                        label: modelData
                    }
                }
            }
        }
    }
    HoverHandler {
        cursorShape: Qt.PointingHandCursor
    }
}
