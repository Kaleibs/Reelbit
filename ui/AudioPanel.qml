pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import QtQuick.Controls.Basic
import "."

// Los controles afectan a la grabación. El volumen que se oye en el escritorio queda
// intacto.
ColumnLayout {
    id: panel
    required property var devices
    required property var audio
    required property bool fetching
    signal change(var selection)
    signal refresh
    spacing: 0
    readonly property bool valid: (audio.output !== "selected" || audio.outputs.length > 0) && (audio.input !== "selected" || audio.inputs.length > 0)
    readonly property bool canDenoise: !!devices.denoise
    readonly property var cleaned: audio.denoise || []
    function level(id) {
        const l = (audio.levels || {})[id];
        return l === undefined ? 1 : l;
    }
    function update(patch) {
        panel.change(Object.assign({}, panel.audio, patch));
    }
    function setLevel(id, v) {
        const levels = Object.assign({}, audio.levels || {});
        if (Math.abs(v - 1) < 0.005)
            delete levels[id];
        else
            levels[id] = v;
        update({
            levels: levels
        });
    }
    function setDenoise(id, on) {
        const list = cleaned.filter(v => v !== id);
        if (on)
            list.push(id);
        update({
            denoise: list
        });
    }
    component DeviceList: ColumnLayout {
        id: group
        required property bool inputSide
        readonly property string key: inputSide ? "input" : "output"
        readonly property string ids: key + "s"
        readonly property var modes: inputSide ? ["none", "default", "selected"] : ["none", "default", "all", "selected"]
        readonly property string mode: panel.audio[key]
        readonly property var checkedIds: panel.audio[ids]
        readonly property var available: panel.devices[ids] || []
        readonly property var rows: available.concat(checkedIds.filter(id => !available.some(d => d.id === id)).map(id => ({
                    id: id,
                    name: id,
                    missing: true
                })))
        function choose(mode, selection) {
            const patch = {};
            patch[key] = mode;
            patch[ids] = selection;
            panel.update(patch);
        }
        function toggle(id) {
            let list = mode === "selected" ? checkedIds.slice() : available.filter(d => mode === "all" || (mode === "default" && d.defaultDevice)).map(d => d.id);
            if (list.includes(id))
                list = list.filter(v => v !== id);
            else
                list.push(id);
            choose(list.length ? "selected" : "none", list);
        }
        Layout.fillWidth: true
        spacing: 10
        RowLayout {
            Layout.fillWidth: true
            spacing: 12
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 3
                Labelx {
                    text: group.inputSide ? I18n.t("Micrófonos") : I18n.t("Sonido del PC")
                    font.pixelSize: Theme.title
                    font.weight: Font.DemiBold
                }
                Labelx {
                    Layout.fillWidth: true
                    font.pixelSize: Theme.small
                    color: Theme.muted
                    text: group.inputSide ? I18n.t("Tu voz y otras entradas.") : group.mode === "all" ? I18n.t("Todo lo que suena, también lo que conectes después.") : I18n.t("El juego, el chat de voz y lo demás que oyes.")
                }
            }
            Segmented {
                objectName: group.key + "-mode"
                model: group.inputSide ? [I18n.t("Nada"), I18n.t("Predeterminado"), I18n.t("Elegir")] : [I18n.t("Nada"), I18n.t("Predeterminado"), I18n.t("Todo"), I18n.t("Elegir")]
                currentIndex: group.modes.indexOf(group.mode)
                onActivated: i => group.choose(group.modes[i], group.checkedIds)
            }
        }
        Rectangle {
            Layout.fillWidth: true
            implicitHeight: deviceColumn.implicitHeight + 8
            radius: 10
            color: Theme.sunk
            Column {
                id: deviceColumn
                x: 4
                y: 4
                width: parent.width - 8
                Labelx {
                    visible: !group.rows.length
                    width: parent.width
                    height: 52
                    horizontalAlignment: Text.AlignHCenter
                    color: Theme.faint
                    text: panel.fetching ? I18n.t("Buscando dispositivos…") : I18n.t("No hay dispositivos")
                }
                Repeater {
                    model: group.rows
                    Item {
                        id: device
                        required property var modelData
                        required property int index
                        readonly property bool chosen: group.mode === "selected" ? group.checkedIds.includes(modelData.id) : group.mode === "all" ? !modelData.missing : group.mode === "default" && !!modelData.defaultDevice
                        readonly property bool clean: group.inputSide && panel.cleaned.includes(modelData.id)
                        width: deviceColumn.width
                        height: 58
                        Rectangle {
                            anchors.fill: parent
                            radius: 7
                            color: pick.hovered ? Theme.bg : "transparent"
                        }
                        Rectangle {
                            visible: device.index > 0
                            x: 12
                            width: parent.width - 24
                            height: 1
                            color: Theme.line
                        }
                        AbstractButton {
                            id: pick
                            objectName: group.key + "-" + device.modelData.id
                            anchors.left: parent.left
                            anchors.right: controls.left
                            anchors.rightMargin: 12
                            height: parent.height
                            hoverEnabled: true
                            focusPolicy: Qt.StrongFocus
                            Accessible.role: Accessible.CheckBox
                            Accessible.name: device.modelData.name
                            Accessible.checked: device.chosen
                            onClicked: group.toggle(device.modelData.id)
                            ToolTip.visible: hovered && (title.truncated || !!device.modelData.missing)
                            ToolTip.text: device.modelData.name
                            ToolTip.delay: 450
                            background: null
                            contentItem: Item {
                                Rectangle {
                                    x: 12
                                    anchors.verticalCenter: parent.verticalCenter
                                    width: 18
                                    height: 18
                                    radius: 5
                                    color: device.chosen ? Theme.paper : "transparent"
                                    border.width: pick.visualFocus ? 2 : 1.5
                                    border.color: pick.visualFocus ? Theme.marker : device.chosen ? Theme.paper : Theme.faint
                                    Icon {
                                        visible: device.chosen
                                        anchors.centerIn: parent
                                        name: "check"
                                        size: 14
                                        stroke: 2.2
                                        color: Theme.ink
                                    }
                                }
                                Column {
                                    x: 44
                                    width: parent.width - 48
                                    anchors.verticalCenter: parent.verticalCenter
                                    spacing: 2
                                    Labelx {
                                        id: title
                                        width: parent.width
                                        text: device.modelData.name
                                        color: device.chosen ? Theme.text : Theme.muted
                                        font.pixelSize: 13
                                        font.weight: Font.Medium
                                    }
                                    Labelx {
                                        visible: !!device.modelData.defaultDevice || !!device.modelData.missing
                                        text: device.modelData.missing ? I18n.t("Desconectado") : I18n.t("Predeterminado del sistema")
                                        font.pixelSize: Theme.small
                                        color: Theme.faint
                                    }
                                }
                            }
                            HoverHandler {
                                cursorShape: Qt.PointingHandCursor
                            }
                        }
                        Row {
                            id: controls
                            anchors.right: parent.right
                            anchors.rightMargin: 12
                            anchors.verticalCenter: parent.verticalCenter
                            spacing: 14
                            AbstractButton {
                                id: denoise
                                objectName: "denoise-" + device.modelData.id
                                visible: group.inputSide
                                anchors.verticalCenter: parent.verticalCenter
                                enabled: device.chosen && panel.canDenoise
                                hoverEnabled: true
                                focusPolicy: Qt.StrongFocus
                                implicitHeight: 28
                                implicitWidth: denoiseRow.implicitWidth + 20
                                opacity: enabled ? 1 : 0.35
                                Accessible.name: I18n.t("Reducir ruido de ") + device.modelData.name
                                onClicked: panel.setDenoise(device.modelData.id, !device.clean)
                                ToolTip.visible: hovered
                                ToolTip.delay: 450
                                ToolTip.text: !panel.canDenoise ? I18n.t("Instala noise-suppression-for-voice para usarlo.") : I18n.t("Quita ventiladores, teclado y ruido de fondo de este micrófono.")
                                background: Rectangle {
                                    radius: 14
                                    color: device.clean ? Theme.alpha(Theme.marker, 0.2) : denoise.hovered ? Theme.hover : "transparent"
                                    border.width: denoise.visualFocus ? 2 : 1
                                    border.color: device.clean || denoise.visualFocus ? Theme.marker : Theme.line
                                }
                                contentItem: Item {
                                    Row {
                                        id: denoiseRow
                                        anchors.centerIn: parent
                                        spacing: 6
                                        Icon {
                                            name: "wave"
                                            size: 15
                                            color: device.clean ? Theme.marker : Theme.muted
                                            anchors.verticalCenter: parent.verticalCenter
                                        }
                                        Labelx {
                                            text: I18n.t("Reducir ruido")
                                            font.pixelSize: Theme.small
                                            font.weight: Font.Medium
                                            color: device.clean ? Theme.marker : Theme.muted
                                        }
                                    }
                                }
                                HoverHandler {
                                    cursorShape: Qt.PointingHandCursor
                                }
                            }
                            Knob {
                                id: dial
                                objectName: "level-" + device.modelData.id
                                anchors.verticalCenter: parent.verticalCenter
                                width: 38
                                height: 38
                                enabled: device.chosen
                                value: panel.level(device.modelData.id)
                                onMoved: v => panel.setLevel(device.modelData.id, v)
                                Accessible.name: I18n.t("Volumen de ") + device.modelData.name
                            }
                            Labelx {
                                anchors.verticalCenter: parent.verticalCenter
                                width: 42
                                numeric: true
                                horizontalAlignment: Text.AlignRight
                                text: Math.round(dial.value * 100) + "\u00a0%"
                                font.pixelSize: 13
                                color: !device.chosen ? Theme.faint : dial.value > 1 ? Theme.marker : Theme.text
                            }
                        }
                    }
                }
            }
        }
    }
    Flickable {
        id: scroll
        Layout.fillWidth: true
        Layout.fillHeight: true
        contentHeight: lists.implicitHeight
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        ScrollBar.vertical: Scroller {}
        ColumnLayout {
            id: lists
            width: scroll.width - 14
            spacing: 26
            DeviceList {
                inputSide: false
            }
            DeviceList {
                inputSide: true
            }
            RowLayout {
                visible: panel.audio.input !== "none" && panel.cleaned.length > 0
                Layout.fillWidth: true
                spacing: 12
                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 3
                    Labelx {
                        text: I18n.t("Intensidad de la reducción")
                        font.weight: Font.Medium
                    }
                    Labelx {
                        Layout.fillWidth: true
                        wrapMode: Text.WordWrap
                        elide: Text.ElideNone
                        font.pixelSize: Theme.small
                        color: Theme.muted
                        text: I18n.t("Fuerte silencia todo lo que no sea voz, pero puede cortar el principio de las frases.")
                    }
                }
                Segmented {
                    model: [I18n.t("Suave"), I18n.t("Media"), I18n.t("Fuerte")]
                    currentIndex: panel.audio.strength === undefined ? 1 : panel.audio.strength
                    onActivated: i => panel.update({
                            strength: i
                        })
                }
            }
        }
    }
    RowLayout {
        Layout.fillWidth: true
        Layout.topMargin: 18
        spacing: 12
        ColumnLayout {
            Layout.fillWidth: true
            spacing: 3
            Labelx {
                text: I18n.t("Pistas separadas")
                font.weight: Font.Medium
            }
            Labelx {
                Layout.fillWidth: true
                wrapMode: Text.WordWrap
                elide: Text.ElideNone
                font.pixelSize: Theme.small
                color: Theme.muted
                text: I18n.t("Cada dispositivo va en su propia pista y puedes ajustarlas al recortar. Algunos reproductores solo suenan con la primera; al compartir, Reelbit las junta.")
            }
        }
        Toggle {
            objectName: "split-tracks"
            checked: !!panel.audio.split
            Accessible.name: I18n.t("Pistas separadas")
            onClicked: panel.update({
                    split: checked
                })
        }
    }
    RowLayout {
        Layout.fillWidth: true
        Layout.topMargin: 14
        Labelx {
            Layout.fillWidth: true
            wrapMode: Text.WordWrap
            elide: Text.ElideNone
            font.pixelSize: Theme.small
            color: panel.valid ? Theme.muted : Theme.marker
            text: !panel.valid ? I18n.t("Marca al menos un dispositivo en cada lista o elige Nada.") : panel.audio.input === "none" && panel.audio.output === "none" ? I18n.t("Los clips se guardarán sin sonido.") : I18n.t("Cada rueda cambia el volumen solo en el clip, no lo que oyes. Doble clic para volver al 100\u00a0%.")
        }
        ActionButton {
            glyph: "refresh"
            text: I18n.t("Buscar dispositivos")
            flat: true
            enabled: !panel.fetching
            onClicked: panel.refresh()
        }
    }
}
