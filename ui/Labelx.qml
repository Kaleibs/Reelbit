import QtQuick
import "."

Text {
    // Los dígitos de ancho fijo evitan que el contador salte al avanzar el vídeo.
    property bool numeric: false
    color: Theme.text
    font.family: Theme.family
    font.pixelSize: Theme.body
    font.features: numeric ? ({ "tnum": 1 }) : ({})
    verticalAlignment: Text.AlignVCenter
    textFormat: Text.PlainText
    elide: Text.ElideRight
}
