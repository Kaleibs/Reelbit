pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import QtQuick.Controls.Basic
import "."

ColumnLayout {
    id: languages
    required property string current
    signal picked(string code)
    spacing: 7
    Labelx {
        Layout.fillWidth: true
        Layout.bottomMargin: 12
        color: Theme.muted
        wrapMode: Text.WordWrap
        text: I18n.t("Elige el idioma de la interfaz y de las notificaciones.")
    }
    Repeater {
        model: [["es", "Español"], ["en", "English"], ["fr", "Français"], ["de", "Deutsch"]]
        AbstractButton {
            id: option
            required property var modelData
            readonly property bool chosen: languages.current === modelData[0]
            objectName: "language-" + modelData[0]
            Layout.fillWidth: true
            implicitHeight: 54
            hoverEnabled: true
            Accessible.name: modelData[1]
            Accessible.role: Accessible.RadioButton
            Accessible.checked: chosen
            onClicked: languages.picked(modelData[0])
            background: Rectangle {
                radius: Theme.radius
                color: option.chosen ? Theme.alpha(Theme.marker, 0.1) : option.hovered ? Theme.hover : Theme.sunk
                border.color: option.chosen || option.visualFocus ? Theme.marker : Theme.line
            }
            contentItem: RowLayout {
                spacing: 14
                Labelx {
                    Layout.leftMargin: 12
                    text: option.modelData[0].toUpperCase()
                    color: option.chosen ? Theme.marker : Theme.muted
                    font.pixelSize: 12
                    font.weight: Font.DemiBold
                }
                Labelx {
                    Layout.fillWidth: true
                    text: option.modelData[1]
                }
                Icon {
                    visible: option.chosen
                    name: "check"
                    color: Theme.marker
                    Layout.rightMargin: 12
                }
            }
            HoverHandler { cursorShape: Qt.PointingHandCursor }
        }
    }
    Item { Layout.fillHeight: true }
}
