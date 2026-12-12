import QtQuick
import QtQuick.Shapes
import "."

// Arrastra en vertical o usa la rueda y las flechas. Un doble clic vuelve al 100 %.
Item {
    id: knob
    property real value: 1
    property real from: 0
    property real to: 1.5
    property real neutral: 1
    property real step: 0.05
    property bool active: true
    signal moved(real value)
    readonly property real fraction: (value - from) / (to - from)
    readonly property real neutralFraction: (neutral - from) / (to - from)
    readonly property bool dragging: drag.pressed
    implicitWidth: 40
    implicitHeight: 40
    activeFocusOnTab: true
    opacity: enabled ? 1 : 0.35
    Accessible.role: Accessible.Dial
    Accessible.name: I18n.t("Volumen")
    Accessible.description: Math.round(value * 100) + "\u00a0%"
    function set(v) {
        v = Math.max(from, Math.min(to, v));
        if (Math.abs(v - neutral) < step / 2)
            v = neutral;
        v = Math.round(v * 100) / 100;
        if (v !== value)
            moved(v);
    }
    Keys.onUpPressed: set(value + step)
    Keys.onRightPressed: set(value + step)
    Keys.onDownPressed: set(value - step)
    Keys.onLeftPressed: set(value - step)
    Keys.onPressed: e => {
        if (e.key === Qt.Key_Home) {
            set(neutral);
            e.accepted = true;
        }
    }
    Shape {
        anchors.fill: parent
        preferredRendererType: Shape.CurveRenderer
        ShapePath {
            strokeColor: Theme.line
            strokeWidth: 3
            fillColor: "transparent"
            capStyle: ShapePath.RoundCap
            PathAngleArc {
                centerX: knob.width / 2
                centerY: knob.height / 2
                radiusX: knob.width / 2 - 2
                radiusY: knob.height / 2 - 2
                startAngle: 135
                sweepAngle: 270
            }
        }
        ShapePath {
            strokeColor: knob.active ? Theme.marker : Theme.faint
            strokeWidth: 3
            fillColor: "transparent"
            capStyle: ShapePath.RoundCap
            PathAngleArc {
                centerX: knob.width / 2
                centerY: knob.height / 2
                radiusX: knob.width / 2 - 2
                radiusY: knob.height / 2 - 2
                startAngle: 135
                sweepAngle: Math.max(0.5, 270 * knob.fraction)
            }
        }
    }
    // Marca del volumen original.
    Rectangle {
        width: 3
        height: 3
        radius: 1.5
        color: Theme.muted
        x: knob.width / 2 + (knob.width / 2 + 3) * Math.cos((135 + 270 * knob.neutralFraction) * Math.PI / 180) - 1.5
        y: knob.height / 2 + (knob.height / 2 + 3) * Math.sin((135 + 270 * knob.neutralFraction) * Math.PI / 180) - 1.5
    }
    Rectangle {
        anchors.centerIn: parent
        width: parent.width - 14
        height: width
        radius: width / 2
        color: drag.containsMouse || knob.dragging ? Theme.lift : Theme.hover
        border.width: knob.activeFocus ? 2 : 1
        border.color: knob.activeFocus ? Theme.marker : Theme.lift
        rotation: 270 * knob.fraction - 135
        Rectangle {
            anchors.horizontalCenter: parent.horizontalCenter
            y: 4
            width: 2
            height: 7
            radius: 1
            color: Theme.text
        }
    }
    MouseArea {
        id: drag
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.SizeVerCursor
        preventStealing: true
        property real originY
        property real originValue
        onPressed: e => {
            knob.forceActiveFocus();
            originY = e.y;
            originValue = knob.value;
        }
        onPositionChanged: e => {
            if (pressed)
                knob.set(originValue + (originY - e.y) / 160 * (knob.to - knob.from));
        }
        onDoubleClicked: knob.set(knob.neutral)
        onWheel: w => knob.set(knob.value + (w.angleDelta.y > 0 ? knob.step : w.angleDelta.y < 0 ? -knob.step : 0))
    }
}
