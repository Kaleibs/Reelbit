import QtQuick
import QtQuick.Controls.Basic
import "."

AbstractButton {
    id: t
    checkable: true
    hoverEnabled: true
    focusPolicy: Qt.StrongFocus
    implicitWidth: 36
    implicitHeight: 20
    opacity: enabled ? 1 : 0.4
    background: Rectangle {
        radius: height / 2
        color: t.checked ? Theme.paper : t.hovered ? Theme.lift : Theme.line
        border.width: t.visualFocus ? 2 : 0
        border.color: Theme.marker
        Behavior on color {
            ColorAnimation {
                duration: 120
            }
        }
        Rectangle {
            width: 14
            height: 14
            radius: 7
            y: 3
            x: t.checked ? parent.width - width - 3 : 3
            color: t.checked ? Theme.ink : Theme.muted
            Behavior on x {
                NumberAnimation {
                    duration: 140
                    easing.type: Easing.OutCubic
                }
            }
        }
    }
    contentItem: Item {}
    HoverHandler {
        cursorShape: Qt.PointingHandCursor
    }
}
