pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls.Basic
import "."

Rectangle {
    id: seg
    property var model: []
    property int currentIndex: -1
    signal activated(int index)
    implicitHeight: 32
    implicitWidth: row.implicitWidth + 6
    radius: Theme.radius
    color: Theme.sunk
    border.color: Theme.line
    opacity: enabled ? 1 : 0.4
    Row {
        id: row
        anchors.centerIn: parent
        spacing: 2
        Repeater {
            model: seg.model
            AbstractButton {
                id: option
                required property int index
                required property string modelData
                readonly property bool current: seg.currentIndex === index
                implicitHeight: 26
                implicitWidth: Math.max(40, caption.implicitWidth + 22)
                hoverEnabled: true
                focusPolicy: Qt.StrongFocus
                Accessible.name: modelData
                onClicked: seg.activated(index)
                background: Rectangle {
                    radius: 6
                    color: option.current ? Theme.lift : option.hovered ? Theme.raised : "transparent"
                    border.width: option.visualFocus ? 2 : 0
                    border.color: Theme.marker
                }
                contentItem: Labelx {
                    id: caption
                    text: option.modelData
                    horizontalAlignment: Text.AlignHCenter
                    font.pixelSize: 13
                    font.weight: Font.Medium
                    color: option.current || option.hovered ? Theme.text : Theme.muted
                }
                HoverHandler {
                    cursorShape: Qt.PointingHandCursor
                }
            }
        }
    }
}
