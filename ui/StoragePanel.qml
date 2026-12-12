pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import QtQuick.Controls.Basic
import "."

ColumnLayout {
    id: panel
    required property var host
    required property int limit
    readonly property var disk: host.disk
    readonly property real library: host.libraryBytes
    readonly property real remaining: limit * 1000000000 - library
    spacing: 10
    RowLayout {
        Layout.fillWidth: true
        Labelx {
            font.weight: Font.Medium
            text: I18n.t("Disco de la biblioteca")
        }
        Labelx {
            Layout.fillWidth: true
            Layout.leftMargin: 6
            font.pixelSize: Theme.small
            color: Theme.muted
            text: panel.disk ? panel.host.size(panel.disk.used) + I18n.t(" usados") : ""
        }
        Labelx {
            objectName: "disk-space"
            color: panel.host.lowSpace ? Theme.marker : Theme.text
            numeric: true
            text: panel.disk ? panel.host.size(panel.disk.available) + I18n.t(" libres de ") + panel.host.size(panel.disk.total) : I18n.t("Espacio no disponible")
        }
    }
    Rectangle {
        id: bar
        visible: !!panel.disk
        Layout.fillWidth: true
        Layout.preferredHeight: 7
        radius: 3.5
        color: Theme.lift
        HoverHandler {
            id: barHover
        }
        ToolTip.visible: barHover.hovered
        ToolTip.text: panel.disk ? I18n.t("El sistema reserva %1 que no están disponibles para grabar.", panel.host.size(Math.max(0, panel.disk.total - panel.disk.used - panel.disk.available))) : ""
        Rectangle {
            height: parent.height
            width: panel.disk ? parent.width * (1 - panel.disk.available / panel.disk.total) : 0
            radius: parent.radius
            color: Theme.faint
        }
        Rectangle {
            height: parent.height
            width: panel.disk ? parent.width * panel.disk.used / panel.disk.total : 0
            radius: parent.radius
            color: Theme.muted
            Rectangle {
                height: parent.height
                width: panel.disk ? Math.min(parent.width, Math.max(0, panel.library) / panel.disk.total * bar.width) : 0
                color: Theme.marker
                radius: parent.radius
            }
        }
    }
    RowLayout {
        Layout.fillWidth: true
        spacing: 8
        Rectangle {
            implicitWidth: 8
            implicitHeight: 8
            radius: 4
            color: Theme.marker
        }
        Labelx {
            text: I18n.t("Biblioteca   ") + panel.host.size(panel.library)
            numeric: true
            font.pixelSize: 13
        }
        Labelx {
            Layout.fillWidth: true
            Layout.leftMargin: 8
            color: Theme.muted
            text: I18n.t("Caché   ") + panel.host.size(panel.host.cacheBytes)
            font.pixelSize: 13
        }
        Labelx {
            objectName: "data-total"
            text: I18n.t("Datos de Reelbit   ") + (panel.library >= 0 && panel.host.cacheBytes >= 0 ? panel.host.size(panel.library + panel.host.cacheBytes) : "—")
            font.weight: Font.Medium
            font.pixelSize: 13
        }
    }
    Labelx {
        Layout.fillWidth: true
        visible: panel.limit > 0 && panel.library >= 0
        color: panel.remaining <= 0 ? Theme.marker : Theme.muted
        font.pixelSize: Theme.small
        text: panel.remaining > 0 ? I18n.t("Quedan %1 hasta el límite de la biblioteca.", panel.host.size(panel.remaining)) : I18n.t("Has alcanzado el límite de la biblioteca.")
    }
}
