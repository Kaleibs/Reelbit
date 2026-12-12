import QtQuick
import QtQuick.Layouts
import "."

// Visor de capturas a pantalla completa.
Item {
    id: view
    required property var host
    property var shot: host.selected
    readonly property bool liked: !!(shot && shot.fav)
    function back() {
        host.selected = null;
    }
    Shortcut {
        sequence: "Esc"
        onActivated: view.back()
    }
    Shortcut {
        sequence: "Ctrl+C"
        onActivated: view.host.run("copy", view.shot)
    }
    Shortcut {
        sequence: "F2"
        onActivated: view.host.rename(view.shot)
    }
    Shortcut {
        sequence: StandardKey.Delete
        onActivated: view.host.trash([view.shot])
    }
    Rectangle {
        anchors.fill: parent
        color: Theme.bg
    }
    ColumnLayout {
        anchors.fill: parent
        anchors.leftMargin: 24
        anchors.rightMargin: 24
        anchors.bottomMargin: 24
        spacing: 0
        RowLayout {
            Layout.fillWidth: true
            Layout.preferredHeight: 60
            spacing: 8
            ActionButton {
                flat: true
                glyph: "back"
                text: I18n.t("Biblioteca")
                onClicked: view.back()
            }
            Labelx {
                Layout.fillWidth: true
                Layout.leftMargin: 12
                text: view.shot ? view.host.label(view.shot) : ""
                font.pixelSize: Theme.title
                font.weight: Font.DemiBold
            }
            Labelx {
                text: view.shot ? view.shot.res + "p  " + view.host.size(view.shot.size) : ""
                color: Theme.faint
                font.pixelSize: 13
                Layout.rightMargin: 8
            }
            ActionButton {
                flat: true
                glyph: "heart"
                filledGlyph: view.liked
                ink: view.liked || hovered ? Theme.text : Theme.muted
                Accessible.name: view.liked ? I18n.t("Quitar de favoritos") : I18n.t("Añadir a favoritos")
                onClicked: view.host.favorite([view.shot], !view.liked)
            }
            ActionButton {
                flat: true
                glyph: "pencil"
                Accessible.name: I18n.t("Renombrar")
                onClicked: view.host.rename(view.shot)
            }
            ActionButton {
                flat: true
                glyph: "trash"
                Accessible.name: I18n.t("Mover a la papelera")
                onClicked: view.host.trash([view.shot])
            }
            ActionButton {
                flat: true
                glyph: "folder"
                Accessible.name: I18n.t("Abrir carpeta")
                onClicked: view.host.reveal()
            }
            ActionButton {
                primary: true
                glyph: "copy"
                text: I18n.t("Copiar")
                onClicked: view.host.run("copy", view.shot)
            }
        }
        Rectangle {
            Layout.fillWidth: true
            Layout.fillHeight: true
            radius: 10
            color: Theme.sunk
            // AnimatedImage muestra imágenes fijas y reproduce los GIF exportados.
            AnimatedImage {
                anchors.fill: parent
                anchors.margins: 1
                source: view.shot ? view.shot.url : ""
                fillMode: Image.PreserveAspectFit
                asynchronous: true
                mipmap: true
            }
        }
    }
}
