import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Layouts
import "."

// Diálogo compartido para renombrar y enviar archivos a la papelera.
Popup {
    id: dialog
    property string title
    property string body
    property string action
    property bool ready: true
    default property alias content: extra.data
    signal confirmed
    parent: Overlay.overlay
    anchors.centerIn: parent
    width: 420
    modal: true
    focus: true
    padding: 24
    closePolicy: Popup.CloseOnEscape | Popup.CloseOnPressOutside
    Overlay.modal: Rectangle {
        color: "#a6000000"
    }
    enter: Transition {
        NumberAnimation {
            property: "opacity"
            from: 0
            to: 1
            duration: 130
        }
    }
    exit: Transition {
        NumberAnimation {
            property: "opacity"
            from: 1
            to: 0
            duration: 110
        }
    }
    function accept() {
        if (!ready)
            return;
        close();
        confirmed();
    }
    background: Rectangle {
        color: Theme.raised
        radius: 14
        border.color: Theme.line
    }
    contentItem: ColumnLayout {
        spacing: 0
        Labelx {
            Layout.fillWidth: true
            text: dialog.title
            font.pixelSize: Theme.title
            font.weight: Font.DemiBold
            wrapMode: Text.WordWrap
            elide: Text.ElideNone
        }
        Labelx {
            visible: !!dialog.body
            Layout.fillWidth: true
            Layout.topMargin: 8
            text: dialog.body
            color: Theme.muted
            wrapMode: Text.WordWrap
            elide: Text.ElideNone
            lineHeight: 1.15
        }
        ColumnLayout {
            id: extra
            Layout.fillWidth: true
            Layout.topMargin: children.length ? 16 : 0
        }
        RowLayout {
            Layout.fillWidth: true
            Layout.topMargin: 22
            spacing: 8
            Item {
                Layout.fillWidth: true
            }
            ActionButton {
                flat: true
                text: I18n.t("Cancelar")
                onClicked: dialog.close()
            }
            ActionButton {
                objectName: "dialog-accept"
                primary: true
                enabled: dialog.ready
                text: dialog.action
                onClicked: dialog.accept()
            }
        }
    }
}
