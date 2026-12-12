pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Effects
import QtMultimedia
import "."

Item {
    id: tile
    required property var host
    required property var modelData
    readonly property bool liked: !!modelData.fav
    readonly property bool still: modelData.kind === "image"
    readonly property bool over: hover.hovered
    readonly property bool picked: !!host.picked[modelData.path]
    readonly property bool selecting: host.pickedCount > 0
    // La vista previa empieza en el mismo fotograma que la miniatura.
    readonly property int startAt: Math.min(modelData.ms / 4, 5000)
    property bool lingered: false
    onOverChanged: if (!over)
        lingered = false
    implicitHeight: preview.height + 52
    Accessible.role: Accessible.Button
    Accessible.name: host.label(modelData)
    HoverHandler {
        id: hover
        cursorShape: Qt.PointingHandCursor
    }
    TapHandler {
        acceptedButtons: Qt.LeftButton
        acceptedModifiers: Qt.NoModifier
        enabled: !heart.hovered && !check.hovered
        onTapped: {
            if (tile.selecting)
                tile.host.pick(tile.modelData);
            else
                tile.host.selected = tile.modelData;
        }
    }
    TapHandler {
        acceptedButtons: Qt.LeftButton
        acceptedModifiers: Qt.ControlModifier
        enabled: !heart.hovered && !check.hovered
        onTapped: tile.host.pick(tile.modelData)
    }
    TapHandler {
        acceptedButtons: Qt.RightButton
        onTapped: tile.host.menu(tile.modelData)
    }
    Thumb {
        id: preview
        width: parent.width
        height: Math.round(width * 9 / 16)
        source: tile.modelData.thumb
        sourceSize.width: 480
    }
    // Esperamos un instante antes de reproducir. Así, al cruzar la galería con el ratón,
    // no ponemos a decodificar una fila entera de vídeos.
    Timer {
        id: linger
        interval: 420
        running: tile.over && !tile.still && !tile.selecting
        onTriggered: tile.lingered = true
    }
    Loader {
        id: peek
        anchors.fill: preview
        active: tile.lingered && tile.over && !tile.selecting
        sourceComponent: Item {
            id: clip
            opacity: player.position > tile.startAt + 60 || (player.position > 0 && player.position < tile.startAt) ? 1 : 0
            Behavior on opacity {
                NumberAnimation {
                    duration: 140
                }
            }
            layer.enabled: true
            layer.effect: MultiEffect {
                maskEnabled: true
                maskSource: corner
                maskThresholdMin: 0.5
                maskSpreadAtMin: 1.0
            }
            MediaPlayer {
                id: player
                source: tile.modelData.url
                videoOutput: out
                loops: MediaPlayer.Infinite
                Component.onCompleted: {
                    setPosition(tile.startAt);
                    play();
                }
            }
            VideoOutput {
                id: out
                anchors.fill: parent
                fillMode: VideoOutput.PreserveAspectCrop
            }
            Rectangle {
                anchors.bottom: parent.bottom
                height: 2
                width: parent.width * player.position / Math.max(1, tile.modelData.ms)
                color: Theme.paper
            }
        }
    }
    Item {
        id: corner
        anchors.fill: preview
        layer.enabled: true
        visible: false
        Rectangle {
            anchors.fill: parent
            radius: Theme.radius
            color: "black"
        }
    }
    Rectangle {
        anchors.fill: preview
        radius: Theme.radius
        color: tile.picked ? Theme.alpha(Theme.marker, 0.14) : tile.over && !peek.item ? Theme.alpha(Theme.text, 0.08) : "transparent"
        border.width: tile.picked ? 2 : 1
        border.color: tile.picked ? Theme.marker : tile.over ? Theme.alpha(Theme.text, 0.22) : Theme.alpha(Theme.text, 0.06)
    }
    Rectangle {
        id: lengthTag
        visible: !tile.still
        anchors {
            right: preview.right
            bottom: preview.bottom
            margins: 8
        }
        radius: 4
        color: Theme.alpha(Theme.sunk, 0.9)
        height: 20
        width: length.implicitWidth + 12
        Labelx {
            id: length
            anchors.centerIn: parent
            numeric: true
            text: tile.host.duration(tile.modelData.ms)
            font.pixelSize: 12
            font.weight: Font.Medium
        }
    }
    AbstractButton {
        id: check
        objectName: "pick-" + tile.modelData.file
        anchors {
            left: preview.left
            top: preview.top
            margins: 7
        }
        width: 28
        height: 28
        hoverEnabled: true
        visible: tile.over || tile.selecting || visualFocus
        focusPolicy: Qt.StrongFocus
        Accessible.name: tile.picked ? I18n.t("Quitar de la selección") : I18n.t("Seleccionar")
        onClicked: tile.host.pick(tile.modelData)
        background: Item {}
        contentItem: Item {
            Rectangle {
                anchors.centerIn: parent
                width: 20
                height: 20
                radius: 10
                color: tile.picked ? Theme.marker : check.hovered ? Theme.alpha(Theme.sunk, 0.9) : Theme.alpha(Theme.sunk, 0.78)
                border.width: tile.picked ? 0 : 1.5
                border.color: check.visualFocus ? Theme.marker : Theme.alpha(Theme.text, 0.85)
                Icon {
                    anchors.centerIn: parent
                    visible: tile.picked || check.hovered
                    name: "check"
                    size: 13
                    stroke: 2.2
                    color: tile.picked ? Theme.ink : Theme.text
                }
            }
        }
        HoverHandler {
            cursorShape: Qt.PointingHandCursor
        }
    }
    AbstractButton {
        id: heart
        anchors {
            right: preview.right
            top: preview.top
            margins: 6
        }
        width: 30
        height: 30
        hoverEnabled: true
        visible: (tile.over || tile.liked || visualFocus) && !tile.selecting
        focusPolicy: Qt.StrongFocus
        Accessible.name: tile.liked ? I18n.t("Quitar de favoritos") : I18n.t("Añadir a favoritos")
        onClicked: tile.host.favorite([tile.modelData], !tile.liked)
        background: Rectangle {
            radius: 15
            color: heart.hovered ? Theme.alpha(Theme.sunk, 0.9) : Theme.alpha(Theme.sunk, 0.78)
            border.width: heart.visualFocus ? 2 : 0
            border.color: Theme.marker
        }
        contentItem: Item {
            Icon {
                anchors.centerIn: parent
                name: "heart"
                size: 16
                filled: tile.liked
                color: tile.liked || heart.hovered ? Theme.text : Theme.muted
            }
        }
        HoverHandler {
            cursorShape: Qt.PointingHandCursor
        }
    }
    Labelx {
        y: preview.height + 10
        width: parent.width
        text: tile.host.label(tile.modelData)
        font.weight: Font.Medium
    }
    // En la tarjeta priorizamos el nombre del juego. La resolución se ve en el editor.
    Row {
        y: preview.height + 31
        width: parent.width
        spacing: 10
        Labelx {
            visible: !!tile.modelData.trimmed
            text: tile.host.edit(tile.modelData)
            color: Theme.marker
            font.pixelSize: Theme.small
        }
        Labelx {
            id: gameName
            visible: !!tile.modelData.game
            width: Math.min(implicitWidth, tile.width - 150)
            text: tile.modelData.game ? tile.modelData.game.name : ""
            color: Theme.muted
            font.pixelSize: Theme.small
        }
        Row {
            visible: tile.modelData.tracks > 1
            spacing: 3
            Icon {
                anchors.verticalCenter: parent.verticalCenter
                name: "layers"
                size: 13
                color: Theme.faint
            }
            Labelx {
                numeric: true
                text: tile.modelData.tracks
                color: Theme.faint
                font.pixelSize: Theme.small
            }
        }
        Labelx {
            numeric: true
            text: tile.host.size(tile.modelData.size)
            color: Theme.faint
            font.pixelSize: Theme.small
        }
    }
}
