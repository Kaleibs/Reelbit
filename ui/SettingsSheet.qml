pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Layouts
import "."

Popup {
    id: sheet
    required property var host
    property int section: 0
    readonly property var sections: [
        [I18n.t("Captura"), "film"],
        [I18n.t("Audio"), "speaker"],
        [I18n.t("Atajos"), "keyboard"],
        [I18n.t("Biblioteca"), "folder"],
        [I18n.t("Temas"), "palette"],
        [I18n.t("Idioma"), "globe"]
    ]
    // Si la combinación de colores deja de ser legible, se puede recuperar
    // el tema de fábrica incluso sin ver los botones del panel.
    Shortcut {
        sequence: "Ctrl+Shift+R"
        enabled: sheet.opened && !sheet.applying && !themes.busy
        onActivated: {
            sheet.section = 4;
            sheet.changeAppearance({theme: "classic"});
        }
    }
    function changeAppearance(values) {
        patch({appearance: Object.assign({}, draft.appearance, values)});
    }
    function finishTheme(op, result, error) {
        themes.finished(op, result, error);
    }
    property var draft: host.opts
    property var outputs: []
    readonly property bool hyprland: !!host.initData.hyprland
    property bool applying: false
    property var sources: ({
            inputs: [],
            outputs: [],
            denoise: false
        })
    property bool fetching: false
    readonly property bool changed: JSON.stringify(draft) !== JSON.stringify(host.opts)
    readonly property bool live: host.recording || host.pending
    // Mantener este cálculo en sincronía con restart_needed() de main.rs. Si el cambio
    // vacía el búfer, hay que avisar antes de aplicarlo.
    readonly property bool restarts: {
        if (!changed || !live)
            return false;
        const strip = o => {
            const c = JSON.parse(JSON.stringify(o));
            delete c.appearance;
            delete c.keys;
            delete c.library;
            delete c.feedback;
            delete c.audio.levels;
            return JSON.stringify(c);
        };
        if (strip(draft) !== strip(host.opts))
            return true;
        const a = host.opts.audio;
        const direct = ((a.output === "none" || a.output === "default") && (a.input === "none" || a.input === "default") && !(a.output === "default" && a.input === "default")) && Object.values(a.levels || {}).every(v => v === 1) && (a.input === "none" || !(a.denoise || []).length);
        return JSON.stringify(draft.audio.levels) !== JSON.stringify(a.levels) && direct;
    }
    function detect() {
        fetching = true;
        host.run("devices");
    }
    function show(tab) {
        section = tab;
        open();
    }
    function patch(p) {
        draft = Object.assign({}, draft, p);
    }
    function setKey(action, value) {
        const keys = Object.assign({}, draft.keys);
        keys[action] = value;
        patch({
            keys: keys
        });
    }
    function syncLogin() {
        login.checked = Qt.binding(() => sheet.host.autoStart);
    }
    onSectionChanged: if (visible && section === 3) {
        host.checkDisk();
        host.run("cache");
    }
    onAboutToShow: {
        host.checkDisk();
        if (section === 3)
            host.run("cache");
        themes.status = "";
        draft = JSON.parse(JSON.stringify(host.opts));
        if (host.initData.x11)
            host.run("monitors");
        detect();
    }
    parent: Overlay.overlay
    anchors.centerIn: parent
    width: Math.min(host.width - 48, 860)
    height: Math.min(host.height - 40, 620)
    modal: true
    focus: true
    padding: 0
    closePolicy: applying || themes.busy ? Popup.NoAutoClose : Popup.CloseOnEscape | Popup.CloseOnPressOutside
    Overlay.modal: Rectangle {
        color: "#a6000000"
    }
    enter: Transition {
        ParallelAnimation {
            NumberAnimation {
                property: "opacity"
                from: 0
                to: 1
                duration: 150
            }
            NumberAnimation {
                property: "scale"
                from: 0.98
                to: 1
                duration: 180
                easing.type: Easing.OutCubic
            }
        }
    }
    exit: Transition {
        NumberAnimation {
            property: "opacity"
            from: 1
            to: 0
            duration: 120
        }
    }
    background: Rectangle {
        color: Theme.raised
        radius: 14
        border.color: Theme.line
    }
    component CommandRow: ColumnLayout {
        id: command
        required property string label
        required property string argument
        Layout.fillWidth: true
        Labelx {
            text: command.label
            font.weight: Font.Medium
        }
        RowLayout {
            Layout.fillWidth: true
            TextField {
                id: line
                Layout.fillWidth: true
                readOnly: true
                selectByMouse: true
                color: Theme.text
                font.family: "monospace"
                text: '"' + sheet.host.initData.executable + '" ' + command.argument
                background: Rectangle {
                    color: Theme.sunk
                    radius: Theme.radius
                    border.color: line.activeFocus ? Theme.marker : Theme.line
                }
            }
            ActionButton {
                text: I18n.t("Copiar")
                glyph: "copy"
                onClicked: {
                    line.selectAll();
                    line.copy();
                    line.deselect();
                }
            }
        }
    }
    component Field: RowLayout {
        id: field
        property string label
        property string hint
        default property alias content: slot.data
        Layout.fillWidth: true
        spacing: 24
        ColumnLayout {
            Layout.fillWidth: true
            spacing: 3
            Labelx {
                Layout.fillWidth: true
                text: field.label
                font.weight: Font.Medium
            }
            Labelx {
                visible: !!field.hint
                Layout.fillWidth: true
                text: field.hint
                color: Theme.muted
                font.pixelSize: Theme.small
                wrapMode: Text.WordWrap
                elide: Text.ElideNone
            }
        }
        Item {
            id: slot
            Layout.preferredWidth: childrenRect.width
            Layout.preferredHeight: childrenRect.height
        }
    }
    contentItem: RowLayout {
        spacing: 0
        ColumnLayout {
            Layout.preferredWidth: 196
            Layout.fillHeight: true
            Layout.margins: 14
            spacing: 2
            Labelx {
                text: I18n.t("Ajustes")
                font.pixelSize: Theme.title
                font.weight: Font.DemiBold
                Layout.leftMargin: 10
                Layout.topMargin: 8
                Layout.bottomMargin: 16
            }
            Repeater {
                model: sheet.sections
                AbstractButton {
                    id: navItem
                    required property int index
                    required property var modelData
                    readonly property bool current: sheet.section === index
                    Layout.fillWidth: true
                    implicitHeight: 36
                    hoverEnabled: true
                    focusPolicy: Qt.StrongFocus
                    Accessible.name: modelData[0]
                    onClicked: sheet.section = index
                    background: Rectangle {
                        radius: Theme.radius
                        color: navItem.current ? Theme.lift : navItem.hovered ? Theme.hover : "transparent"
                        border.width: navItem.visualFocus ? 2 : 0
                        border.color: Theme.marker
                    }
                    contentItem: Row {
                        leftPadding: 10
                        spacing: 10
                        Icon {
                            anchors.verticalCenter: parent.verticalCenter
                            name: navItem.modelData[1]
                            size: 17
                            color: navItem.current ? Theme.text : Theme.muted
                        }
                        Labelx {
                            anchors.verticalCenter: parent.verticalCenter
                            text: navItem.modelData[0]
                            font.weight: Font.Medium
                            color: navItem.current || navItem.hovered ? Theme.text : Theme.muted
                        }
                    }
                    HoverHandler {
                        cursorShape: Qt.PointingHandCursor
                    }
                }
            }
            Item {
                Layout.fillHeight: true
            }
            ActionButton {
                visible: sheet.live
                Layout.fillWidth: true
                flat: true
                glyph: "stop"
                filledGlyph: true
                ink: hovered ? Theme.tally : Theme.muted
                text: sheet.host.pending ? I18n.t("Cancelar captura") : I18n.t("Detener captura")
                onClicked: sheet.host.toggle()
            }
        }
        Rectangle {
            Layout.preferredWidth: 1
            Layout.fillHeight: true
            color: Theme.line
        }
        ColumnLayout {
            Layout.fillWidth: true
            Layout.fillHeight: true
            Layout.margins: 28
            Layout.topMargin: 22
            spacing: 0
            RowLayout {
                Layout.fillWidth: true
                Layout.bottomMargin: 22
                Labelx {
                    Layout.fillWidth: true
                    text: sheet.sections[sheet.section][0]
                    font.pixelSize: Theme.heading
                    font.weight: Font.DemiBold
                }
                ActionButton {
                    glyph: "close"
                    flat: true
                    enabled: !sheet.applying && !themes.busy
                    Accessible.name: I18n.t("Cerrar ajustes")
                    onClicked: sheet.close()
                }
            }
            StackLayout {
                Layout.fillWidth: true
                Layout.fillHeight: true
                currentIndex: sheet.section
                enabled: !sheet.applying && !themes.busy
                ColumnLayout {
                    spacing: sheet.height < 580 ? 8 : 16
                    Field {
                        label: I18n.t("Guardar los últimos")
                        hint: sheet.hyprland ? I18n.t("Lo que se guarda al pulsar %1.", I18n.key(sheet.draft.keys.save.label)) : ""
                        Segmented {
                            readonly property var values: [15, 30, 60, 120, 300]
                            model: ["15 s", "30 s", "1 min", "2 min", "5 min"]
                            currentIndex: values.indexOf(sheet.draft.seconds)
                            onActivated: i => sheet.patch({
                                    seconds: values[i]
                                })
                        }
                    }
                    Field {
                        label: I18n.t("Resolución máxima")
                        hint: I18n.t("Si tu monitor es más pequeño, se graba a su tamaño.")
                        Segmented {
                            readonly property var values: ["1280x720", "1920x1080", "2560x1440"]
                            model: ["720p", "1080p", "1440p"]
                            currentIndex: values.indexOf(sheet.draft.size)
                            onActivated: i => sheet.patch({
                                    size: values[i]
                                })
                        }
                    }
                    Field {
                        label: I18n.t("Fotogramas por segundo")
                        Segmented {
                            readonly property var values: [30, 60]
                            model: ["30", "60"]
                            currentIndex: values.indexOf(sheet.draft.fps)
                            onActivated: i => sheet.patch({
                                    fps: values[i]
                                })
                        }
                    }
                    RateControl {
                        id: videoRate
                        Layout.fillWidth: true
                        manual: sheet.draft.mbps
                        automatic: sheet.host.autoRate(sheet.draft)
                        maximum: sheet.host.initData.maxMbps
                        seconds: sheet.draft.seconds
                        available: sheet.host.disk ? sheet.host.disk.available : -1
                        onPicked: n => sheet.patch({ mbps: n })
                    }
                    Rectangle {
                        Layout.fillWidth: true
                        Layout.preferredHeight: 1
                        color: Theme.line
                    }
                    Field {
                        label: I18n.t("Empezar al iniciar sesión")
                        hint: I18n.t("La captura arranca en segundo plano al entrar en el escritorio.")
                        Toggle {
                            id: login
                            checked: sheet.host.autoStart
                            enabled: !sheet.host.changingLogin
                            Accessible.name: I18n.t("Empezar al iniciar sesión")
                            onClicked: {
                                sheet.host.changingLogin = true;
                                sheet.host.run("autostart", {
                                    enabled: checked
                                });
                            }
                        }
                    }
                    Field {
                        visible: !!sheet.host.initData.x11
                        label: I18n.t("Monitor")
                        hint: sheet.draft.x11Monitor && !sheet.outputs.includes(sheet.draft.x11Monitor) ? I18n.t("El monitor ya no está disponible. Elige otro en Ajustes.") : ""
                        ComboBox {
                            width: 204
                            model: [I18n.t("Primera pantalla")].concat(sheet.outputs)
                            currentIndex: sheet.draft.x11Monitor ? sheet.outputs.indexOf(sheet.draft.x11Monitor) + 1 || -1 : 0
                            onActivated: i => sheet.patch({x11Monitor: i ? sheet.outputs[i - 1] : ""})
                        }
                    }
                    Field {
                        label: I18n.t("Monitor")
                        visible: !sheet.host.initData.x11
                        hint: I18n.t("El selector de tu escritorio puede recordar la pantalla elegida.")
                        ActionButton {
                            text: I18n.t("Elegir otro")
                            enabled: !sheet.live
                            onClicked: sheet.host.run("forget")
                            ToolTip.visible: hovered && sheet.live
                            ToolTip.delay: 300
                            ToolTip.text: I18n.t("Detén la captura primero.")
                        }
                    }
                    Item {
                        Layout.fillHeight: true
                    }
                    Labelx {
                        Layout.fillWidth: true
                        wrapMode: Text.WordWrap
                        elide: Text.ElideNone
                        color: Theme.faint
                        font.pixelSize: Theme.small
                        text: I18n.t("Búfer de vídeo en RAM · ≈ %1. Solo se escribe en disco al guardar.", sheet.host.size(videoRate.estimate * 1000000))
                    }
                }
                AudioPanel {
                    id: mixer
                    audio: sheet.draft.audio
                    devices: sheet.sources
                    fetching: sheet.fetching
                    onChange: selection => sheet.patch({
                            audio: selection
                        })
                    onRefresh: sheet.detect()
                }
                ColumnLayout {
                    spacing: 22
                    ColumnLayout {
                        visible: !sheet.hyprland
                        Layout.fillWidth: true
                        spacing: 20
                        Labelx {
                            Layout.fillWidth: true
                            wrapMode: Text.WordWrap
                            elide: Text.ElideNone
                            color: Theme.muted
                            text: I18n.t("Copia cada comando en los atajos de teclado de tu escritorio y asígnale una tecla, por ejemplo F8 y F9. Funcionan con la galería cerrada.")
                        }
                        CommandRow {
                            label: I18n.t("Guardar clip")
                            argument: "--save"
                        }
                        CommandRow {
                            label: I18n.t("Capturar pantalla")
                            argument: "--shot"
                        }
                    }
                    Field {
                        visible: sheet.hyprland
                        label: I18n.t("Guardar clip")
                        hint: I18n.t("Guarda lo que tienes en el búfer. Necesita la captura activada.")
                        KeyCapture {
                            value: sheet.draft.keys.save
                            onPicked: v => sheet.setKey("save", v)
                        }
                    }
                    Field {
                        visible: sheet.hyprland
                        label: I18n.t("Capturar pantalla")
                        hint: I18n.t("Guarda una imagen del monitor activo y la copia al portapapeles.")
                        KeyCapture {
                            value: sheet.draft.keys.shot
                            onPicked: v => sheet.setKey("shot", v)
                        }
                    }
                    Labelx {
                        visible: sheet.hyprland
                        Layout.fillWidth: true
                        wrapMode: Text.WordWrap
                        elide: Text.ElideNone
                        lineHeight: 1.2
                        color: Theme.muted
                        font.pixelSize: 13
                        text: I18n.t("Sirve cualquier tecla, sola o con Ctrl, Alt, Mayús o Super, y también los botones laterales del ratón. Si Hyprland ya usa una combinación, no llegará hasta aquí: elige otra.")
                    }
                    Item {
                        Layout.fillHeight: true
                    }
                    Labelx {
                        visible: sheet.hyprland
                        Layout.fillWidth: true
                        wrapMode: Text.WrapAnywhere
                        elide: Text.ElideNone
                        color: Theme.faint
                        font.pixelSize: Theme.small
                        text: I18n.t("Hyprland carga los atajos desde ") + (sheet.host.initData.keysFile || "~/.config/reelbit/hyprland.lua")
                    }
                }
                ColumnLayout {
                    spacing: sheet.height < 580 ? 10 : 18
                    StoragePanel {
                        Layout.fillWidth: true
                        host: sheet.host
                        limit: sheet.draft.library.limit
                    }
                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 6
                        RowLayout {
                            Layout.fillWidth: true
                            Labelx {
                                Layout.fillWidth: true
                                text: I18n.t("Espacio máximo")
                                font.weight: Font.Medium
                            }
                            Segmented {
                                objectName: "library-limit"
                                readonly property var values: [0, 25, 50, 100, 200, 500]
                                model: [I18n.t("Sin límite"), "25 GB", "50 GB", "100 GB", "200 GB", "500 GB"]
                                currentIndex: values.indexOf(sheet.draft.library.limit)
                                onActivated: i => sheet.patch({
                                        library: {
                                            limit: values[i]
                                        }
                                    })
                            }
                        }
                        Labelx {
                            Layout.fillWidth: true
                            wrapMode: Text.WordWrap
                            elide: Text.ElideNone
                            font.pixelSize: Theme.small
                            color: sheet.draft.library.limit ? Theme.marker : Theme.muted
                            text: sheet.draft.library.limit ? I18n.t("Al guardar, se eliminan los archivos más antiguos sin pasar por la papelera. Se conservan los favoritos y el archivo recién guardado.") : I18n.t("Reelbit no borra archivos automáticamente.")
                        }
                    }
                    Rectangle {
                        Layout.fillWidth: true
                        Layout.preferredHeight: 1
                        color: Theme.line
                    }
                    Field {
                        label: I18n.t("Sonido al guardar")
                        hint: I18n.t("Un aviso corto al guardar un clip o una captura, para saberlo sin salir del juego.")
                        Toggle {
                            objectName: "feedback-sound"
                            checked: sheet.draft.feedback.sound
                            Accessible.name: I18n.t("Sonido al guardar")
                            onClicked: sheet.patch({
                                    feedback: Object.assign({}, sheet.draft.feedback, {
                                        sound: checked
                                    })
                                })
                        }
                    }
                    Field {
                        label: I18n.t("Notificación al guardar")
                        hint: I18n.t("Dice qué juego se ha guardado. Los errores se avisan siempre.")
                        Toggle {
                            objectName: "feedback-notify"
                            checked: sheet.draft.feedback.notify
                            Accessible.name: I18n.t("Notificación al guardar")
                            onClicked: sheet.patch({
                                    feedback: Object.assign({}, sheet.draft.feedback, {
                                        notify: checked
                                    })
                                })
                        }
                    }
                    Item {
                        Layout.fillHeight: true
                    }
                    Labelx {
                        Layout.fillWidth: true
                        wrapMode: Text.WordWrap
                        elide: Text.ElideNone
                        color: Theme.faint
                        font.pixelSize: Theme.small
                        text: sheet.host.initData.path || "Vídeos/Reelbit"
                    }
                }
                ThemePanel {
                    id: themes
                    appearance: sheet.draft.appearance
                    onChange: values => sheet.changeAppearance(values)
                    onTransfer: (op, data) => sheet.host.run(op, data)
                }
                LanguagePanel {
                    current: sheet.draft.appearance.language
                    onPicked: code => sheet.changeAppearance({language: code})
                }
            }
            RowLayout {
                Layout.fillWidth: true
                Layout.topMargin: 20
                spacing: 8
                Labelx {
                    Layout.fillWidth: true
                    wrapMode: Text.WordWrap
                    elide: Text.ElideNone
                    font.pixelSize: Theme.small
                    color: sheet.restarts ? Theme.marker : Theme.muted
                    text: sheet.restarts ? I18n.t("Al aplicar se reinicia la captura y se pierde lo que no hayas guardado.") : sheet.changed && sheet.live ? I18n.t("Se aplica sin detener la captura.") : ""
                }
                ActionButton {
                    visible: sheet.changed
                    flat: true
                    text: I18n.t("Descartar")
                    enabled: !sheet.applying && !themes.busy
                    onClicked: sheet.close()
                }
                ActionButton {
                    Layout.minimumWidth: 96
                    primary: true
                    enabled: !sheet.applying && !themes.busy && (!sheet.changed || mixer.valid)
                    text: sheet.applying ? I18n.t("Aplicando…") : !sheet.changed ? I18n.t("Listo") : sheet.restarts ? I18n.t("Aplicar y reiniciar") : I18n.t("Guardar")
                    onClicked: {
                        if (!sheet.changed) {
                            sheet.close();
                            return;
                        }
                        sheet.applying = true;
                        sheet.host.run(sheet.live ? "apply" : "settings", sheet.draft);
                    }
                }
            }
        }
    }
}
