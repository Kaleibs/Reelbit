import QtQuick
import "."

// El borde inferior da relieve a la tecla.
Item {
    id: cap
    property string label
    property bool large: false
    property bool dim: false
    readonly property int lip: large ? 4 : 2
    implicitHeight: large ? 56 : 22
    implicitWidth: Math.max(implicitHeight, name.implicitWidth + (large ? 32 : 12))
    opacity: dim ? 0.5 : 1
    Rectangle {
        anchors.fill: parent
        radius: cap.large ? 10 : 5
        color: Theme.sunk
    }
    Rectangle {
        id: face
        width: parent.width
        height: parent.height - cap.lip
        radius: cap.large ? 10 : 5
        color: cap.large ? Theme.raised : Theme.hover
        border.color: cap.large ? Theme.lift : Theme.line
        Labelx {
            id: name
            anchors.centerIn: parent
            text: cap.label
            font.pixelSize: cap.large ? 20 : 11
            font.weight: Font.Medium
            color: Theme.text
        }
    }
}
