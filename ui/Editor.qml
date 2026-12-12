pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Layouts
import QtQuick.Effects
import QtMultimedia
import "."

Item {
    id: view
    required property var host
    property var movie: host.selected
    property int total: movie ? movie.ms : 0
    property int start: 0
    property int end: total
    property string strip: ""
    property bool playing: player.playbackState === MediaPlayer.PlayingState
    readonly property bool liked: !!(movie && movie.fav)
    // El marco vertical se desplaza entre 0 (izquierda) y 1 (derecha).
    property bool sharing: false
    property string format: "original"
    property int limit: 0
    property real crop: 0.5
    property bool copyAfter: true
    readonly property int tracks: movie && movie.tracks ? movie.tracks : 0
    property var volumes: []
    readonly property bool tooLong: format === "gif" && end - start > 20000
    function trackName(i) {
        const names = movie && movie.trackNames;
        return names && names[i] ? I18n.t(names[i]) : I18n.t("Pista ") + (i + 1);
    }
    function volume(i) {
        return volumes[i] === undefined ? 1 : volumes[i];
    }
    function setVolume(i, v) {
        const copy = volumes.slice();
        while (copy.length < tracks)
            copy.push(1);
        copy[i] = Math.round(v * 100) / 100;
        volumes = copy;
    }
    function levels() {
        const out = [];
        for (let i = 0; i < tracks; i++)
            out.push(volume(i));
        return out;
    }
    function share() {
        if (host.working || tooLong)
            return;
        player.pause();
        host.working = true;
        host.run("export", {
            path: movie.path,
            from: start,
            to: end,
            format: format,
            limit: format === "gif" ? 0 : limit,
            crop: crop,
            volumes: levels(),
            copy: copyAfter
        });
    }
    function exported(ok) {
        if (ok)
            sharing = false;
    }
    function time(ms) {
        return host.duration(ms) + I18n.decimal + String(Math.floor(ms % 1000 / 10)).padStart(2, "0");
    }
    function play() {
        if (playing)
            player.pause();
        else {
            if (player.position < start || player.position >= end - 20)
                player.setPosition(start);
            player.play();
        }
    }
    function mark(left, ms) {
        player.pause();
        if (left)
            start = Math.max(0, Math.min(end - 100, Math.round(ms)));
        else
            end = Math.min(total, Math.max(start + 100, Math.round(ms)));
        player.setPosition(left ? start : end);
    }
    function back() {
        if (!host.working) {
            player.stop();
            host.selected = null;
        }
    }
    function exportClip() {
        if (host.working)
            return;
        player.pause();
        host.working = true;
        host.run("trim", {
            path: movie.path,
            from: start,
            to: end,
            volumes: levels()
        });
    }
    Component.onCompleted: host.run("frames", movie)
    Shortcut {
        sequence: "Space"
        onActivated: view.play()
    }
    Shortcut {
        sequence: "Esc"
        onActivated: view.sharing ? view.sharing = false : view.back()
    }
    Shortcut {
        sequence: "I"
        onActivated: view.mark(true, player.position)
    }
    Shortcut {
        sequence: "O"
        onActivated: view.mark(false, player.position)
    }
    Shortcut {
        sequence: "Left"
        onActivated: {
            player.pause();
            player.setPosition(Math.max(0, player.position - 100));
        }
    }
    Shortcut {
        sequence: "Right"
        onActivated: {
            player.pause();
            player.setPosition(Math.min(view.total, player.position + 100));
        }
    }
    Shortcut {
        sequence: "Ctrl+S"
        onActivated: view.exportClip()
    }
    Shortcut {
        sequence: "Ctrl+Shift+S"
        onActivated: view.sharing = true
    }
    Shortcut {
        sequence: "F2"
        onActivated: view.host.rename(view.movie)
    }
    MediaPlayer {
        id: player
        source: view.movie ? view.movie.url : ""
        videoOutput: screen
        audioOutput: AudioOutput {
            id: audio
            volume: volumeSlider.value
        }
        onPositionChanged: if (view.playing && player.position >= view.end) {
            pause();
            setPosition(view.start);
        }
        onErrorOccurred: (code, msg) => view.host.notice(I18n.t("No se pudo reproducir el vídeo."))
    }
    Rectangle {
        anchors.fill: parent
        color: Theme.bg
    }
    ColumnLayout {
        anchors.top: parent.top
        anchors.bottom: parent.bottom
        anchors.left: parent.left
        anchors.right: sharePanel.left
        anchors.leftMargin: 24
        anchors.rightMargin: 24
        anchors.bottomMargin: 20
        spacing: 0
        RowLayout {
            Layout.fillWidth: true
            Layout.preferredHeight: 60
            spacing: 12
            ActionButton {
                flat: true
                glyph: "back"
                text: I18n.t("Biblioteca")
                enabled: !view.host.working
                onClicked: view.back()
            }
            Labelx {
                Layout.fillWidth: true
                Layout.leftMargin: 8
                text: view.movie ? view.host.label(view.movie) : ""
                font.pixelSize: Theme.title
                font.weight: Font.DemiBold
            }
            Labelx {
                text: view.movie ? (view.movie.game ? view.movie.game.name + "   " : "") + view.movie.res + "p" : ""
                color: Theme.faint
                font.pixelSize: 13
                Layout.rightMargin: 4
            }
            ActionButton {
                flat: true
                glyph: "heart"
                filledGlyph: view.liked
                ink: view.liked || hovered ? Theme.text : Theme.muted
                Accessible.name: view.liked ? I18n.t("Quitar de favoritos") : I18n.t("Añadir a favoritos")
                onClicked: view.host.favorite([view.movie], !view.liked)
            }
            ActionButton {
                flat: true
                glyph: "more"
                Accessible.name: I18n.t("Más acciones")
                onClicked: view.host.menu(view.movie)
            }
            ActionButton {
                objectName: "share-open"
                glyph: "share"
                text: I18n.t("Compartir")
                selected: view.sharing
                enabled: view.total >= 100
                onClicked: view.sharing = !view.sharing
            }
            ActionButton {
                visible: !view.sharing
                text: view.host.working ? I18n.t("Guardando…") : I18n.t("Guardar recorte")
                primary: true
                glyph: "cut"
                enabled: !view.host.working && view.total >= 100
                onClicked: view.exportClip()
            }
        }
        Rectangle {
            Layout.fillWidth: true
            Layout.fillHeight: true
            radius: 10
            color: Theme.sunk
            clip: true
            Image {
                id: poster
                anchors.fill: parent
                source: view.movie ? view.movie.thumb : ""
                fillMode: Image.PreserveAspectFit
                visible: player.position === 0 && !view.playing
            }
            VideoOutput {
                id: screen
                anchors.fill: parent
                visible: view.playing || player.position !== 0
                endOfStreamPolicy: VideoOutput.KeepLastFrame
            }
            MouseArea {
                anchors.fill: parent
                onClicked: view.play()
                cursorShape: Qt.PointingHandCursor
            }
            // Esta es la zona que se conserva al exportar en vertical.
            Item {
                id: frame
                objectName: "vertical-frame"
                visible: view.sharing && view.format === "vertical"
                readonly property rect picture: poster.paintedWidth > 0 ? Qt.rect((parent.width - poster.paintedWidth) / 2, (parent.height - poster.paintedHeight) / 2, poster.paintedWidth, poster.paintedHeight) : Qt.rect((parent.width - Math.min(parent.width, parent.height * 16 / 9)) / 2, (parent.height - Math.min(parent.height, parent.width * 9 / 16)) / 2, Math.min(parent.width, parent.height * 16 / 9), Math.min(parent.height, parent.width * 9 / 16))
                readonly property real w: picture.height * 9 / 16
                x: picture.x
                y: picture.y
                width: picture.width
                height: picture.height
                Rectangle {
                    width: window.x
                    height: parent.height
                    color: "#b3000000"
                }
                Rectangle {
                    x: window.x + window.width
                    width: parent.width - x
                    height: parent.height
                    color: "#b3000000"
                }
                Rectangle {
                    id: window
                    x: view.crop * (frame.width - frame.w)
                    width: frame.w
                    height: parent.height
                    color: "transparent"
                    border.width: 2
                    border.color: Theme.marker
                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.SizeHorCursor
                        property real grab
                        onPressed: e => grab = e.x
                        onPositionChanged: e => {
                            if (pressed) {
                                const left = mapToItem(frame, e.x, 0).x - grab;
                                view.crop = Math.max(0, Math.min(1, left / Math.max(1, frame.width - frame.w)));
                            }
                        }
                    }
                }
            }
            Rectangle {
                anchors.centerIn: parent
                visible: !view.playing && !frame.visible
                width: 64
                height: 64
                radius: 32
                color: Theme.alpha(Theme.paper, 0.9)
                Icon {
                    anchors.centerIn: parent
                    anchors.horizontalCenterOffset: 2
                    name: "play"
                    filled: true
                    size: 28
                    color: Theme.ink
                }
            }
        }
        RowLayout {
            Layout.fillWidth: true
            Layout.preferredHeight: 64
            spacing: 10
            AbstractButton {
                id: playButton
                implicitWidth: 38
                implicitHeight: 38
                hoverEnabled: true
                focusPolicy: Qt.StrongFocus
                Accessible.name: view.playing ? I18n.t("Pausar") : I18n.t("Reproducir")
                onClicked: view.play()
                background: Rectangle {
                    radius: 19
                    color: playButton.hovered ? Qt.lighter(Theme.paper, 1.1) : Theme.paper
                    border.width: playButton.visualFocus ? 2 : 0
                    border.color: Theme.marker
                }
                contentItem: Item {
                    Icon {
                        anchors.centerIn: parent
                        anchors.horizontalCenterOffset: view.playing ? 0 : 1
                        name: view.playing ? "pause" : "play"
                        filled: !view.playing
                        stroke: 2.2
                        size: 18
                        color: Theme.ink
                    }
                }
                HoverHandler {
                    cursorShape: Qt.PointingHandCursor
                }
            }
            Row {
                Layout.leftMargin: 6
                spacing: 6
                Labelx {
                    numeric: true
                    text: view.time(player.position)
                    font.pixelSize: Theme.title
                    font.weight: Font.Medium
                }
                Labelx {
                    numeric: true
                    text: "/ " + view.time(view.total)
                    color: Theme.faint
                    font.pixelSize: Theme.title
                }
            }
            Item {
                Layout.fillWidth: true
            }
            ActionButton {
                flat: true
                text: I18n.t("Marcar inicio")
                keyHint: "I"
                onClicked: view.mark(true, player.position)
            }
            ActionButton {
                flat: true
                text: I18n.t("Marcar final")
                keyHint: "O"
                onClicked: view.mark(false, player.position)
            }
            Item {
                Layout.preferredWidth: 12
            }
            ActionButton {
                flat: true
                glyph: audio.muted || volumeSlider.value === 0 ? "muted" : "speaker"
                Accessible.name: audio.muted ? I18n.t("Activar sonido") : I18n.t("Silenciar")
                onClicked: audio.muted = !audio.muted
            }
            Slider {
                id: volumeSlider
                Layout.preferredWidth: 96
                value: 0.7
                Accessible.name: I18n.t("Volumen de reproducción")
                background: Rectangle {
                    x: volumeSlider.leftPadding
                    y: volumeSlider.topPadding + volumeSlider.availableHeight / 2 - height / 2
                    width: volumeSlider.availableWidth
                    height: 3
                    radius: 2
                    color: Theme.lift
                    Rectangle {
                        width: volumeSlider.visualPosition * parent.width
                        height: parent.height
                        radius: 2
                        color: audio.muted ? Theme.faint : Theme.text
                    }
                }
                handle: Rectangle {
                    x: volumeSlider.leftPadding + volumeSlider.visualPosition * (volumeSlider.availableWidth - width)
                    y: volumeSlider.topPadding + volumeSlider.availableHeight / 2 - height / 2
                    width: 12
                    height: 12
                    radius: 6
                    color: volumeSlider.pressed ? Qt.lighter(Theme.paper, 1.1) : Theme.paper
                    border.width: volumeSlider.visualFocus ? 2 : 0
                    border.color: Theme.marker
                }
            }
        }
        Item {
            id: timeline
            Layout.fillWidth: true
            Layout.preferredHeight: 64
            Layout.leftMargin: 6
            Layout.rightMargin: 6
            readonly property real a: width * view.start / Math.max(1, view.total)
            readonly property real b: width * view.end / Math.max(1, view.total)
            Item {
                id: film
                anchors.fill: parent
                layer.enabled: true
                layer.effect: MultiEffect {
                    maskEnabled: true
                    maskSource: filmMask
                    maskThresholdMin: 0.5
                    maskSpreadAtMin: 1.0
                }
                Rectangle {
                    anchors.fill: parent
                    color: Theme.raised
                }
                Image {
                    anchors.fill: parent
                    source: view.strip
                    asynchronous: true
                    fillMode: Image.Stretch
                }
                Rectangle {
                    width: timeline.a
                    height: parent.height
                    color: Theme.alpha(Theme.sunk, 0.77)
                }
                Rectangle {
                    x: timeline.b
                    width: parent.width - x
                    height: parent.height
                    color: Theme.alpha(Theme.sunk, 0.77)
                }
            }
            Item {
                id: filmMask
                anchors.fill: parent
                layer.enabled: true
                visible: false
                Rectangle {
                    anchors.fill: parent
                    radius: Theme.radius
                    color: "black"
                }
            }
            Rectangle {
                x: timeline.a
                width: timeline.b - x
                height: parent.height
                color: "transparent"
                border.width: 2
                border.color: Theme.marker
            }
            MouseArea {
                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                function seek(px) {
                    player.pause();
                    player.setPosition(Math.min(view.total, Math.max(0, Math.round(px / width * view.total))));
                }
                onPressed: e => seek(e.x)
                onPositionChanged: e => {
                    if (pressed)
                        seek(e.x);
                }
            }
            Repeater {
                model: 2
                Rectangle {
                    id: handle
                    required property int index
                    x: index === 0 ? timeline.a - width + 2 : timeline.b - 2
                    width: 12
                    height: parent.height
                    radius: 4
                    color: Theme.marker
                    Accessible.name: index === 0 ? I18n.t("Inicio del recorte") : I18n.t("Final del recorte")
                    Rectangle {
                        anchors.centerIn: parent
                        width: 2
                        height: 18
                        radius: 1
                        color: Theme.ink
                    }
                    MouseArea {
                        anchors.fill: parent
                        anchors.margins: -4
                        cursorShape: Qt.SizeHorCursor
                        property real origin
                        onPressed: e => {
                            origin = mapToItem(timeline, e.x, 0).x - (handle.index === 0 ? timeline.a : timeline.b);
                        }
                        onPositionChanged: e => {
                            if (pressed)
                                view.mark(handle.index === 0, (mapToItem(timeline, e.x, 0).x - origin) * view.total / timeline.width);
                        }
                    }
                }
            }
            Item {
                x: Math.min(parent.width, player.position * parent.width / Math.max(view.total, 1)) - 1
                y: -8
                width: 2
                height: parent.height + 12
                Rectangle {
                    width: 2
                    height: parent.height
                    color: Theme.paper
                }
                Rectangle {
                    anchors.horizontalCenter: parent.horizontalCenter
                    width: 10
                    height: 10
                    radius: 5
                    color: Theme.paper
                }
            }
        }
        RowLayout {
            Layout.fillWidth: true
            Layout.topMargin: 12
            spacing: 2
            ActionButton {
                flat: true
                glyph: "left"
                Accessible.name: I18n.t("Adelantar el inicio")
                onClicked: view.mark(true, view.start - 100)
            }
            Labelx {
                numeric: true
                text: view.time(view.start)
                color: Theme.muted
            }
            ActionButton {
                flat: true
                glyph: "right"
                Accessible.name: I18n.t("Retrasar el inicio")
                onClicked: view.mark(true, view.start + 100)
            }
            Item {
                Layout.fillWidth: true
            }
            Labelx {
                numeric: true
                text: I18n.t("Recorte de ") + view.time(view.end - view.start)
                color: Theme.marker
                font.weight: Font.Medium
            }
            Item {
                Layout.fillWidth: true
            }
            ActionButton {
                flat: true
                glyph: "left"
                Accessible.name: I18n.t("Adelantar el final")
                onClicked: view.mark(false, view.end - 100)
            }
            Labelx {
                numeric: true
                text: view.time(view.end)
                color: Theme.muted
            }
            ActionButton {
                flat: true
                glyph: "right"
                Accessible.name: I18n.t("Retrasar el final")
                onClicked: view.mark(false, view.end + 100)
            }
        }
        // Aquí se escucha una pista cada vez. Al guardar se aplican los volúmenes de
        // todas.
        RowLayout {
            objectName: "track-mixer"
            visible: view.tracks > 1
            Layout.fillWidth: true
            Layout.topMargin: 10
            spacing: 8
            Icon {
                name: "layers"
                size: 16
                color: Theme.faint
            }
            Repeater {
                model: view.tracks
                Rectangle {
                    id: lane
                    required property int index
                    readonly property bool heard: player.activeAudioTrack === index
                    Layout.fillWidth: true
                    Layout.maximumWidth: 320
                    implicitHeight: 38
                    radius: Theme.radius
                    color: Theme.raised
                    border.color: heard ? Theme.alpha(Theme.text, 0.24) : "transparent"
                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 4
                        anchors.rightMargin: 10
                        spacing: 6
                        ActionButton {
                            flat: true
                            glyph: "speaker"
                            selected: lane.heard
                            implicitWidth: 30
                            implicitHeight: 30
                            Accessible.name: I18n.t("Escuchar ") + view.trackName(lane.index)
                            onClicked: player.activeAudioTrack = lane.index
                            ToolTip.visible: hovered
                            ToolTip.delay: 450
                            ToolTip.text: I18n.t("Escuchar esta pista en la vista previa")
                        }
                        Labelx {
                            Layout.fillWidth: true
                            Layout.minimumWidth: 40
                            text: view.trackName(lane.index)
                            font.pixelSize: 13
                            color: lane.heard ? Theme.text : Theme.muted
                        }
                        Slider {
                            id: gain
                            objectName: "track-" + lane.index
                            Layout.preferredWidth: 72
                            from: 0
                            to: 2
                            stepSize: 0.05
                            value: view.volume(lane.index)
                            Accessible.name: I18n.t("Volumen de ") + view.trackName(lane.index)
                            onMoved: view.setVolume(lane.index, value)
                            background: Rectangle {
                                x: gain.leftPadding
                                y: gain.topPadding + gain.availableHeight / 2 - height / 2
                                width: gain.availableWidth
                                height: 3
                                radius: 2
                                color: Theme.lift
                                Rectangle {
                                    width: gain.visualPosition * parent.width
                                    height: parent.height
                                    radius: 2
                                    color: Theme.marker
                                }
                            }
                            handle: Rectangle {
                                x: gain.leftPadding + gain.visualPosition * (gain.availableWidth - width)
                                y: gain.topPadding + gain.availableHeight / 2 - height / 2
                                width: 12
                                height: 12
                                radius: 6
                                color: Theme.marker
                                border.width: gain.visualFocus ? 2 : 0
                                border.color: Theme.paper
                            }
                        }
                        Labelx {
                            numeric: true
                            Layout.preferredWidth: 44
                            horizontalAlignment: Text.AlignRight
                            text: Math.round(gain.value * 100) + "\u00a0%"
                            font.pixelSize: Theme.small
                            color: gain.value === 1 ? Theme.faint : Theme.marker
                        }
                    }
                }
            }
        }
    }
    Rectangle {
        id: sharePanel
        objectName: "share-panel"
        anchors.top: parent.top
        anchors.bottom: parent.bottom
        anchors.right: parent.right
        width: view.sharing ? 336 : 0
        visible: view.sharing
        color: Theme.raised
        Rectangle {
            width: 1
            height: parent.height
            color: Theme.line
        }
        ColumnLayout {
            anchors.fill: parent
            anchors.margins: 22
            anchors.topMargin: 14
            spacing: 0
            RowLayout {
                Layout.fillWidth: true
                Layout.preferredHeight: 32
                Layout.bottomMargin: 18
                Labelx {
                    Layout.fillWidth: true
                    text: I18n.t("Compartir")
                    font.pixelSize: Theme.title
                    font.weight: Font.DemiBold
                }
                ActionButton {
                    flat: true
                    glyph: "close"
                    Accessible.name: I18n.t("Cerrar")
                    onClicked: view.sharing = false
                }
            }
            Labelx {
                text: I18n.t("Formato")
                font.weight: Font.Medium
                Layout.bottomMargin: 8
            }
            Segmented {
                objectName: "share-format"
                readonly property var values: ["original", "vertical", "gif"]
                model: [I18n.t("Original"), I18n.t("Vertical 9:16"), "GIF"]
                currentIndex: values.indexOf(view.format)
                onActivated: i => view.format = values[i]
            }
            Labelx {
                Layout.fillWidth: true
                Layout.topMargin: 8
                wrapMode: Text.WordWrap
                elide: Text.ElideNone
                font.pixelSize: Theme.small
                color: Theme.muted
                text: view.format === "vertical" ? I18n.t("Para TikTok, Shorts o Reels. Arrastra el marco para elegir el encuadre.") : view.format === "gif" ? I18n.t("Sin sonido, a 15 FPS y de hasta 20 segundos.") : I18n.t("El recorte tal cual, en MP4.")
            }
            Labelx {
                visible: view.format !== "gif"
                text: I18n.t("Tamaño máximo")
                font.weight: Font.Medium
                Layout.topMargin: 22
                Layout.bottomMargin: 8
            }
            Segmented {
                objectName: "share-limit"
                visible: view.format !== "gif"
                readonly property var values: [0, 10, 50, 500]
                model: [I18n.t("Sin límite"), "10 MB", "50 MB", "500 MB"]
                currentIndex: values.indexOf(view.limit)
                onActivated: i => view.limit = values[i]
            }
            Labelx {
                visible: view.format !== "gif"
                Layout.fillWidth: true
                Layout.topMargin: 8
                wrapMode: Text.WordWrap
                elide: Text.ElideNone
                font.pixelSize: Theme.small
                color: Theme.muted
                text: view.limit === 10 ? I18n.t("Lo que Discord deja enviar sin Nitro. Reelbit baja la calidad lo justo para que quepa.") : view.limit ? I18n.t("Reelbit ajusta la calidad para que quepa en %1 MB.", view.limit) : I18n.t("Misma calidad que el original.")
            }
            Labelx {
                visible: view.tracks > 1 && view.format !== "gif"
                Layout.fillWidth: true
                Layout.topMargin: 14
                wrapMode: Text.WordWrap
                elide: Text.ElideNone
                font.pixelSize: Theme.small
                color: Theme.muted
                text: I18n.t("Las %1 pistas se juntan con los volúmenes que elijas debajo del vídeo.", view.tracks)
            }
            RowLayout {
                Layout.fillWidth: true
                Layout.topMargin: 22
                Labelx {
                    Layout.fillWidth: true
                    text: I18n.t("Copiar al terminar")
                    font.weight: Font.Medium
                }
                Toggle {
                    objectName: "share-copy"
                    checked: view.copyAfter
                    Accessible.name: I18n.t("Copiar al terminar")
                    onClicked: view.copyAfter = checked
                }
            }
            Labelx {
                Layout.fillWidth: true
                Layout.topMargin: 4
                wrapMode: Text.WordWrap
                elide: Text.ElideNone
                font.pixelSize: Theme.small
                color: Theme.muted
                text: I18n.t("Queda en el portapapeles como archivo: pégalo en Discord o en el navegador.")
            }
            Item {
                Layout.fillHeight: true
            }
            Labelx {
                Layout.fillWidth: true
                Layout.bottomMargin: 10
                wrapMode: Text.WordWrap
                elide: Text.ElideNone
                font.pixelSize: Theme.small
                numeric: true
                color: view.tooLong ? Theme.marker : Theme.muted
                text: view.tooLong ? I18n.t("Un GIF puede durar hasta 20 segundos. Acorta el recorte.") : I18n.t("Se exporta el tramo marcado: ") + view.time(view.end - view.start) + "."
            }
            ActionButton {
                objectName: "share-export"
                Layout.fillWidth: true
                primary: true
                glyph: "share"
                enabled: !view.host.working && !view.tooLong
                text: view.host.working ? I18n.t("Exportando…") : I18n.t("Exportar")
                onClicked: view.share()
            }
        }
    }
}
