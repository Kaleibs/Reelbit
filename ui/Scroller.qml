import QtQuick
import QtQuick.Controls.Basic
import "."

ScrollBar {
    id: bar
    policy: ScrollBar.AsNeeded
    padding: 3
    contentItem: Rectangle {
        implicitWidth: 6
        implicitHeight: 6
        radius: 3
        color: bar.pressed ? Theme.faint : Theme.lift
        opacity: bar.active ? 1 : 0
        Behavior on opacity {
            NumberAnimation {
                duration: 200
            }
        }
    }
}
