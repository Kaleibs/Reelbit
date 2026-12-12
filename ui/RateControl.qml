pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Layouts
import "."

ColumnLayout {
    id: rate
    required property int manual
    required property int automatic
    required property int maximum
    required property int seconds
    required property real available
    readonly property int mbps: manual || automatic
    readonly property real estimate: mbps * seconds / 8
    readonly property bool low: available >= 0 && available < estimate * 1000000
    signal picked(int mbps)
    spacing: 3
    RowLayout {
        Layout.fillWidth: true
        spacing: 12
        Labelx {
            text: I18n.t("Tasa de vídeo")
            font.weight: Font.Medium
        }
        ActionButton {
            objectName: "rate-auto"
            text: "Auto"
            implicitHeight: 26
            selected: !rate.manual
            ink: selected ? Theme.marker : hovered ? Theme.text : Theme.muted
            Accessible.name: I18n.t("Automático, ") + rate.automatic + " Mbps"
            onClicked: rate.picked(0)
            ToolTip.visible: hovered
            ToolTip.text: I18n.t("Según la resolución y los FPS · ") + rate.automatic + " Mbps"
        }
        Slider {
            id: slider
            objectName: "rate-slider"
            Layout.fillWidth: true
            Layout.preferredHeight: 28
            from: 1
            to: rate.maximum
            stepSize: 1
            snapMode: Slider.SnapAlways
            value: rate.mbps
            Accessible.name: I18n.t("Tasa de vídeo en Mbps")
            onMoved: rate.picked(Math.round(value))
            background: Rectangle {
                x: slider.leftPadding
                y: (slider.height - height) / 2
                width: slider.availableWidth
                height: 4
                radius: 2
                color: Theme.lift
                Rectangle {
                    width: slider.visualPosition * parent.width
                    height: parent.height
                    radius: 2
                    color: rate.manual ? Theme.marker : Theme.muted
                }
            }
            handle: Rectangle {
                x: slider.leftPadding + slider.visualPosition * (slider.availableWidth - width)
                y: (slider.height - height) / 2
                implicitWidth: 14
                implicitHeight: 14
                radius: 7
                color: slider.pressed ? Theme.marker : Theme.paper
                border.width: slider.visualFocus ? 2 : 0
                border.color: Theme.marker
            }
        }
        Labelx {
            Layout.preferredWidth: 74
            numeric: true
            horizontalAlignment: Text.AlignRight
            font.weight: Font.Medium
            text: rate.mbps + " Mbps"
        }
    }
    Labelx {
        Layout.fillWidth: true
        font.pixelSize: Theme.small
        color: rate.low ? Theme.marker : Theme.muted
        text: "≈ " + Number(rate.estimate.toFixed(1)).toString().replace(".", I18n.decimal) + I18n.t(" MB por clip sin audio. ")
            + (rate.low ? I18n.t("Puede que no quepa en el disco.") : I18n.t("Más Mbps, más detalle y más espacio."))
        wrapMode: Text.WordWrap
        elide: Text.ElideNone
    }
}
