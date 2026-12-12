pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Layouts
import QtQuick.Dialogs
import QtCore
import "."

ApplicationWindow {
    id: app
    width: Math.min(1200, Screen.width - 60)
    height: Math.min(780, Screen.height - 96)
    minimumWidth: 860
    minimumHeight: 560
    visible: true
    color: Theme.bg
    title: "Reelbit"
    font.family: Theme.family
    palette.window: Theme.raised
    palette.windowText: Theme.text
    palette.text: Theme.text
    palette.base: Theme.sunk
    palette.button: Theme.raised
    palette.buttonText: Theme.text
    palette.highlight: Theme.marker
    palette.highlightedText: Theme.ink
    palette.toolTipBase: Theme.lift
    palette.toolTipText: Theme.text
    palette.placeholderText: Theme.faint
    property var initData: JSON.parse(backend.init())
    property var opts: initData.settings
    // Al cerrar sin guardar volvemos a las preferencias que había al abrir.
    readonly property var preview: settings.visible ? settings.draft.appearance : opts.appearance
    Binding { target: Theme; property: "appearance"; value: app.preview }
    Binding { target: I18n; property: "language"; value: app.preview.language }
    Binding { target: I18n; property: "messages"; value: app.initData.messages }
    property var clips: []
    property var disk: null
    property bool readingDisk: false
    property real libraryBytes: -1
    property real cacheBytes: -1
    readonly property bool lowSpace: !!disk && disk.available < Math.min(5000000000, disk.total * 0.05)
    function checkDisk() {
        if (!readingDisk) {
            readingDisk = true;
            run("disk");
        }
    }
    function autoRate(options) {
        return initData.autoMbps[options.size] * options.fps / 60;
    }
    property string stamp: ""
    property bool scanning: false
    property bool working: false
    property bool takingShot: false
    property bool recording: false
    property bool pending: false
    property bool autoStart: false
    property bool changingLogin: false
    property int page: 0
    property var selected: null
    readonly property var names: [I18n.t("Clips"), I18n.t("Capturas"), I18n.t("Favoritos")]
    readonly property string saveKey: initData.hyprland ? I18n.key(opts.keys.save.label) : ""
    readonly property string shotKey: initData.hyprland ? I18n.key(opts.keys.shot.label) : ""
    // Las versiones antiguas identificaban los favoritos por un hash. En el primer escaneo
    // los pasamos al índice de la biblioteca.
    Settings {
        id: prefs
        property string hearts: "{}"
    }
    property var picked: ({})
    readonly property int pickedCount: Object.keys(picked).length
    readonly property var pickedClips: clips.filter(c => !!picked[c.path])
    property string game: ""
    property var target: null
    readonly property string query: search.text.trim().toLowerCase()
    function onPage(c, i) {
        return i === 0 ? c.kind !== "image" : i === 1 ? c.kind === "image" : !!c.fav;
    }
    readonly property var paged: clips.filter(c => onPage(c, page))
    readonly property var games: {
        const seen = {};
        const out = [];
        for (const c of paged) {
            if (!c.game)
                continue;
            if (!seen[c.game.name]) {
                seen[c.game.name] = {
                    name: c.game.name,
                    cover: c.cover || "",
                    count: 0
                };
                out.push(seen[c.game.name]);
            }
            seen[c.game.name].count++;
        }
        return out.sort((a, b) => b.count - a.count);
    }
    readonly property var shown: paged.filter(c => (!game || (c.game && c.game.name === game)) && (!query || label(c).toLowerCase().includes(query) || c.name.toLowerCase().includes(query) || (c.game && c.game.name.toLowerCase().includes(query))))
    readonly property var groups: {
        const out = [];
        let current = null;
        for (const c of shown) {
            const label = day(c.date);
            if (!current || current.label !== label) {
                current = {
                    label: label,
                    items: []
                };
                out.push(current);
            }
            current.items.push(c);
        }
        return out;
    }
    function count(i) {
        return clips.filter(c => onPage(c, i)).length;
    }
    function plural(n, one, many) {
        return n + " " + (n === 1 ? one : many);
    }
    function things(list) {
        const shots = list.filter(c => c.kind === "image").length;
        return shots === list.length ? plural(list.length, I18n.t("captura"), I18n.t("capturas")) : shots ? plural(list.length, I18n.t("archivo"), I18n.t("archivos")) : plural(list.length, I18n.t("clip"), I18n.t("clips"));
    }
    // Actualizamos la tarjeta al hacer clic. El siguiente escaneo confirma el cambio.
    function patchClips(files, change) {
        clips = clips.map(c => files.includes(c.file) ? Object.assign({}, c, change) : c);
        if (selected && files.includes(selected.file))
            selected = Object.assign({}, selected, change);
    }
    function favorite(list, on) {
        const files = list.map(c => c.file);
        patchClips(files, {
            fav: on
        });
        run("favorite", {
            names: files,
            on: on
        });
    }
    function pick(c) {
        const copy = Object.assign({}, picked);
        if (copy[c.path])
            delete copy[c.path];
        else
            copy[c.path] = true;
        picked = copy;
    }
    function pickAll() {
        const all = {};
        for (const c of shown)
            all[c.path] = true;
        picked = all;
    }
    function trash(list) {
        if (!list.length || working)
            return;
        target = list;
        bin.open();
    }
    function rename(c) {
        target = [c];
        newName.text = c.name;
        renamer.open();
        newName.forceActiveFocus();
        newName.selectAll();
    }
    function copyFiles(list) {
        run("copyFiles", {
            paths: list.map(c => c.path)
        });
    }
    function menu(c) {
        target = [c];
        actions.popup();
    }
    // El prefijo del archivo indica qué tipo de copia se exportó. Solo traducimos la
    // etiqueta que se ve en la galería.
    function edit(c) {
        const m = c.name.match(/^(Recorte|Vertical|GIF|Compartir) · /);
        return I18n.t(!m ? "Recorte" : m[1] === "Compartir" ? "Comprimido" : m[1]);
    }
    function run(action, params) {
        backend.run(action, JSON.stringify(params || {}));
    }
    function notice(msg) {
        message.text = msg;
        toast.open();
        hide.restart();
    }
    function refresh() {
        if (scanning)
            return;
        stamp = backend.stamp();
        scanning = true;
        run("scan");
    }
    function update() {
        const changed = backend.stamp();
        if (changed !== stamp || pending) {
            recording = backend.ready();
            if (recording)
                pending = false;
            if (changed !== stamp) {
                retry.count = 0;
                refresh();
            }
        }
    }
    function toggle() {
        if (pending || recording)
            run("stop");
        else {
            pending = true;
            run("start", opts);
        }
    }
    function save() {
        if (recording && !working) {
            working = true;
            run("save");
        }
    }
    function duration(ms) {
        const s = Math.floor(ms / 1000);
        return Math.floor(s / 60) + ":" + String(s % 60).padStart(2, "0");
    }
    function span(s) {
        return s < 60 ? s + I18n.t(" segundos") : s === 60 ? I18n.t("1 minuto") : s / 60 + I18n.t(" minutos");
    }
    function size(n) {
        if (n === null || n < 0 || !isFinite(n))
            return "—";
        const units = ["B", "kB", "MB", "GB", "TB", "PB"];
        let i = 0;
        while (n >= 1000 && i < units.length - 1) {
            n /= 1000;
            ++i;
        }
        return Number(n.toFixed(i === 0 ? 0 : i >= 4 ? 2 : 1)).toString().replace(".", I18n.decimal) + " " + units[i];
    }
    // La fecha ya aparece en la cabecera del grupo. Para los nombres automáticos basta con
    // mostrar la hora.
    function label(c) {
        const base = c.name.replace(/^(Recorte|Vertical|GIF|Compartir) · /, "");
        const m = base.match(/^(Replay|Captura)_\d{4}-\d{2}-\d{2}_(\d{2})-(\d{2})-\d{2}/);
        if (m)
            return (c.kind === "image" ? I18n.t("Captura de pantalla") + " " : "Clip ") + m[2] + ":" + m[3];
        return base.replace(/_/g, " ");
    }
    function day(ms) {
        const d = new Date(ms);
        const now = new Date();
        const diff = Math.round((new Date(now.getFullYear(), now.getMonth(), now.getDate()) - new Date(d.getFullYear(), d.getMonth(), d.getDate())) / 86400000);
        if (diff === 0)
            return I18n.t("Hoy");
        if (diff === 1)
            return I18n.t("Ayer");
        const locale = I18n.locale;
        const pattern = I18n.language === "es" ? "d 'de' MMMM" : I18n.language === "de" ? "d. MMMM" : I18n.language === "en" ? "MMMM d" : "d MMMM";
        const year = d.getFullYear() === now.getFullYear() ? "" : I18n.language === "es" ? " 'de' yyyy" : I18n.language === "en" ? ", yyyy" : " yyyy";
        const s = d.toLocaleDateString(locale, diff > 1 && diff < 7 ? "dddd" : pattern + year);
        return s.charAt(0).toUpperCase() + s.slice(1);
    }
    function emptyTitle() {
        if (scanning)
            return I18n.t("Cargando…");
        if (game && !query)
            return I18n.t("Nada de %1 aquí", app.game);
        if (query)
            return I18n.t("Nada coincide con «%1»", search.text.trim());
        if (blank.shotsPage)
            return shotKey ? I18n.t("Pulsa %1 para capturar la pantalla", app.shotKey) : I18n.t("Capturar pantalla");
        if (page === 2)
            return I18n.t("Aún no tienes favoritos");
        if (recording)
            return saveKey ? I18n.t("Pulsa %1 durante la partida", app.saveKey) : I18n.t("Guardar clip");
        if (pending)
            return initData.x11 ? I18n.t("Iniciando captura…") : I18n.t("Elige un monitor");
        return I18n.t("Activa la captura para empezar");
    }
    function emptyHint() {
        if (game && !query)
            return I18n.t("Elige Todos para ver el resto.");
        if (query)
            return I18n.t("Busca por hora, por juego o por nombre de archivo.");
        if (blank.shotsPage)
            return I18n.t("Se guarda en tu biblioteca y se copia al portapapeles. Funciona aunque la captura de vídeo esté apagada.");
        if (page === 2)
            return I18n.t("Marca un clip o una captura con el corazón para tenerlos a mano.");
        if (recording)
            return I18n.t("Reelbit guarda los últimos %1. También puedes arrastrar un vídeo a esta ventana.", app.span(app.opts.seconds));
        if (pending)
            return initData.x11 ? "" : I18n.t("Elige la pantalla en el selector de tu escritorio. Puedes recordar la elección si aparece esa opción.");
        if (!saveKey)
            return I18n.t("Usa Guardar clip o configura una tecla en Ajustes → Atajos.");
        return I18n.t("Después, pulsa %1 en la partida para guardar los últimos %2.", app.saveKey, app.span(app.opts.seconds));
    }
    function reveal() {
        Qt.openUrlExternally(initData.folder);
    }
    onClosing: e => {
        if (working) {
            e.accepted = false;
            notice(I18n.t("Espera a que termine el guardado."));
        } else if (recording || pending)
            backend.remind();
    }
    Component.onCompleted: {
        checkDisk();
        run("login");
        recording = backend.ready();
        refresh();
        if (!recording)
            run("check");
    }
    onActiveChanged: if (active && stamp) {
        update();
        checkDisk();
    }
    Timer {
        interval: 15000
        running: app.active && app.visible
        repeat: true
        onTriggered: app.checkDisk()
    }
    Timer {
        id: retry
        property int count: 0
        interval: 1800
        onTriggered: {
            count++;
            app.refresh();
        }
    }
    Timer {
        interval: app.pending ? 700 : 2500
        running: app.visible
        repeat: true
        onTriggered: app.update()
    }
    Timer {
        interval: 2400
        running: app.pending
        repeat: true
        onTriggered: app.run("check")
    }
    Connections {
        target: backend
        function onDone(op, result, error) {
            const r = JSON.parse(result);
            if (op === "importTheme" || op === "exportTheme") {
                settings.finishTheme(op, r, error);
                return;
            }
            if (op === "monitors") {
                settings.outputs = r || [];
                return;
            }
            if (op === "shot") {
                app.takingShot = false;
                if (!error) {
                    app.notice(I18n.t(r));
                    app.refresh();
                }
            }
            if (op === "disk") {
                app.readingDisk = false;
                app.disk = r;
                return;
            }
            if (op === "cache") {
                app.cacheBytes = r ?? -1;
                return;
            }
            if (op === "devices") {
                settings.fetching = false;
                if (!error)
                    settings.sources = r;
            }
            if (op === "apply" || op === "settings") {
                settings.applying = false;
                if (!error) {
                    app.opts = settings.draft;
                    settings.close();
                    const restarted = op === "apply" && r !== "live";
                    if (restarted) {
                        app.recording = false;
                        app.pending = true;
                        app.update();
                    }
                    app.notice(restarted ? I18n.t("Ajustes guardados. La captura se ha reiniciado.") : I18n.t("Ajustes guardados"));
                }
            }
            if (op === "autostart" || op === "login") {
                app.changingLogin = false;
                if (!error)
                    app.autoStart = r;
                settings.syncLogin();
            }
            if (op === "forget" && !error)
                app.notice(I18n.t("Elige el monitor la próxima vez que actives la captura."));
            if (op === "scan") {
                app.scanning = false;
                if (!error) {
                    app.clips = r.clips;
                    app.libraryBytes = r.libraryBytes;
                    app.checkDisk();
                    if (settings.visible && settings.section === 3)
                        app.run("cache");
                    const known = {};
                    for (const c of r.clips)
                        known[c.path] = true;
                    const still = Object.keys(app.picked).filter(p => known[p]);
                    if (still.length !== app.pickedCount) {
                        const kept = {};
                        for (const p of still)
                            kept[p] = true;
                        app.picked = kept;
                    }
                    const hearts = JSON.parse(prefs.hearts);
                    if (Object.keys(hearts).length) {
                        const old = r.clips.filter(c => hearts[c.id] && !c.fav);
                        if (old.length)
                            app.favorite(old, true);
                        prefs.hearts = "{}";
                    }
                    if (r.skipped && retry.count < 3)
                        retry.restart();
                }
            }
            if (op === "favorite" && error)
                app.refresh();
            if (op === "trash") {
                app.working = false;
                app.picked = {};
                if (r)
                    app.notice(I18n.t(r === 1 ? "%1 archivo movido a la papelera" : "%1 archivos movidos a la papelera", r));
                app.refresh();
            }
            if (op === "rename" && !error) {
                if (app.selected && app.target && app.selected.path === app.target[0].path)
                    app.selected = Object.assign({}, app.selected, r);
                app.refresh();
            }
            if (op === "copyFiles" && !error)
                app.notice(I18n.t("Copiado. Pégalo en Discord o en una carpeta."));
            if (op === "export") {
                app.working = false;
                if (editor.item && editor.item.exported)
                    editor.item.exported(!error);
                if (!error) {
                    app.notice(editor.item && editor.item.copyAfter ? I18n.t("Listo y copiado. Pégalo donde quieras compartirlo.") : I18n.t("Exportado a la biblioteca"));
                    app.refresh();
                }
            }
            if (op === "check" && !app.recording) {
                if (!r && app.pending)
                    app.notice(I18n.t("Captura cancelada o no disponible."));
                app.pending = r;
            }
            if (op === "stop" || (op === "start" && error)) {
                app.pending = false;
                app.recording = false;
            }
            if (op === "start" && !error)
                app.update();
            if (op === "copy" && !error)
                app.notice(I18n.t("Captura copiada"));
            if (op === "trash" && app.selected && app.target && app.target.some(c => c.path === app.selected.path))
                app.selected = null;
            if (op === "save" || op === "import" || op === "trim") {
                app.working = false;
                if (!error) {
                    app.selected = null;
                    search.clear();
                    app.page = op === "import" && r && /\.(png|jpe?g|webp)$/i.test(r) ? 1 : 0;
                    app.notice(op === "trim" ? I18n.t("Recorte guardado como copia") : op === "import" ? I18n.t("Archivo importado") : I18n.t("Clip guardado"));
                    app.refresh();
                }
            }
            if (op === "frames" && r && editor.item && app.selected && r.id === app.selected.id)
                editor.item.strip = r.url;
            if (error)
                app.notice(I18n.error(error));
        }
    }
    FileDialog {
        id: picker
        title: I18n.t("Importar a Reelbit")
        nameFilters: [I18n.t("Vídeos e imágenes") + " (*.mp4 *.mkv *.webm *.mov *.m4v *.png *.jpg *.jpeg *.webp *.MP4 *.MOV *.MKV *.PNG *.JPG)"]
        onAccepted: {
            app.working = true;
            app.run("import", selectedFile.toString());
        }
    }
    Shortcut {
        sequence: "Ctrl+F"
        enabled: !app.selected && !settings.opened
        onActivated: {
            search.forceActiveFocus();
            search.selectAll();
        }
    }
    Shortcut {
        sequence: "Ctrl+O"
        enabled: !app.selected && !app.working && !settings.opened
        onActivated: picker.open()
    }
    Shortcut {
        sequence: "Ctrl+,"
        enabled: !settings.opened
        onActivated: settings.show(0)
    }
    Shortcut {
        sequence: "Ctrl+A"
        enabled: !app.selected && !search.activeFocus && !settings.opened
        onActivated: app.pickAll()
    }
    Shortcut {
        sequence: "Esc"
        enabled: !app.selected && app.pickedCount > 0 && !settings.opened
        onActivated: app.picked = {}
    }
    Shortcut {
        sequences: [StandardKey.Delete, "Backspace"]
        enabled: !app.selected && app.pickedCount > 0 && !search.activeFocus && !settings.opened
        onActivated: app.trash(app.pickedClips)
    }
    Item {
        id: library
        anchors.fill: parent
        visible: !app.selected
        readonly property int pad: app.width >= 1080 ? 32 : 22
        Item {
            id: bar
            width: parent.width
            height: 60
            MouseArea {
                anchors.fill: parent
                onPressed: app.startSystemMove()
            }
            RowLayout {
                anchors {
                    fill: parent
                    leftMargin: library.pad
                    rightMargin: library.pad - 8
                }
                spacing: 6
                Image {
                    source: "reelbit.svg"
                    sourceSize.width: 48
                    sourceSize.height: 48
                    Layout.preferredWidth: 22
                    Layout.preferredHeight: 22
                }
                Labelx {
                    text: "Reelbit"
                    font.pixelSize: Theme.title
                    font.weight: Font.DemiBold
                    Layout.leftMargin: 4
                    Layout.rightMargin: app.width > 980 ? 28 : 14
                }
                Repeater {
                    model: app.names
                    AbstractButton {
                        id: tab
                        required property int index
                        required property string modelData
                        readonly property bool current: app.page === index
                        implicitHeight: 32
                        implicitWidth: tabRow.implicitWidth + 24
                        hoverEnabled: true
                        focusPolicy: Qt.StrongFocus
                        Accessible.name: modelData
                        onClicked: {
                            app.page = index;
                            app.game = "";
                            app.picked = {};
                            list.positionViewAtBeginning();
                        }
                        background: Rectangle {
                            radius: Theme.radius
                            color: tab.current ? Theme.raised : tab.hovered ? Theme.alpha(Theme.text, 0.12) : "transparent"
                            border.width: tab.visualFocus ? 2 : 0
                            border.color: Theme.marker
                        }
                        contentItem: Item {
                            Row {
                                id: tabRow
                                anchors.centerIn: parent
                                spacing: 7
                                Labelx {
                                    text: tab.modelData
                                    font.pixelSize: Theme.body
                                    font.weight: Font.Medium
                                    color: tab.current || tab.hovered ? Theme.text : Theme.muted
                                }
                                Labelx {
                                    numeric: true
                                    visible: text !== "0"
                                    text: String(app.count(tab.index))
                                    font.pixelSize: Theme.small
                                    color: Theme.faint
                                    anchors.verticalCenter: parent.verticalCenter
                                }
                            }
                        }
                        HoverHandler {
                            cursorShape: Qt.PointingHandCursor
                        }
                    }
                }
                Item {
                    Layout.fillWidth: true
                }
                ActionButton {
                    objectName: "storage-button"
                    flat: true
                    glyph: "drive"
                    text: app.width >= 1060 && app.disk ? app.size(app.disk.available) + I18n.t(" libres") : ""
                    ink: app.lowSpace ? Theme.marker : hovered ? Theme.text : Theme.muted
                    Accessible.name: I18n.t("Almacenamiento de la biblioteca")
                    onClicked: settings.show(3)
                    ToolTip.visible: hovered
                    ToolTip.delay: 300
                    ToolTip.text: I18n.t("Biblioteca") + " · " + app.size(app.libraryBytes) + (app.disk ? "\n" + app.size(app.disk.available) + I18n.t(" libres de ") + app.size(app.disk.total) : "")
                }
                Rectangle {
                    Layout.preferredWidth: app.width > 1100 ? 222 : 155
                    Layout.preferredHeight: 32
                    radius: Theme.radius
                    color: search.activeFocus ? Theme.sunk : Theme.raised
                    border.color: search.activeFocus ? Theme.lift : "transparent"
                    Icon {
                        name: "search"
                        size: 16
                        color: Theme.faint
                        x: 10
                        anchors.verticalCenter: parent.verticalCenter
                    }
                    TextField {
                        id: search
                        anchors.fill: parent
                        leftPadding: 34
                        rightPadding: 30
                        placeholderText: I18n.t("Buscar")
                        placeholderTextColor: Theme.faint
                        color: Theme.text
                        selectionColor: Theme.marker
                        selectedTextColor: Theme.ink
                        font.family: Theme.family
                        font.pixelSize: 13
                        background: null
                        selectByMouse: true
                        Keys.onEscapePressed: {
                            clear();
                            focus = false;
                        }
                    }
                    AbstractButton {
                        anchors.right: parent.right
                        anchors.rightMargin: 4
                        anchors.verticalCenter: parent.verticalCenter
                        width: 24
                        height: 24
                        visible: !!search.text
                        Accessible.name: I18n.t("Borrar búsqueda")
                        onClicked: search.clear()
                        contentItem: Icon {
                            name: "close"
                            size: 14
                            color: Theme.muted
                        }
                    }
                }
                Item {
                    Layout.preferredWidth: 6
                }
                ActionButton {
                    glyph: "plus"
                    flat: true
                    enabled: !app.working
                    Accessible.name: I18n.t("Importar")
                    onClicked: picker.open()
                    ToolTip.visible: hovered
                    ToolTip.delay: 450
                    ToolTip.text: I18n.t("Importar un vídeo o una imagen")
                }
                ActionButton {
                    glyph: "folder"
                    flat: true
                    Accessible.name: I18n.t("Abrir carpeta")
                    onClicked: app.reveal()
                    ToolTip.visible: hovered
                    ToolTip.delay: 450
                    ToolTip.text: I18n.t("Abrir la carpeta (") + app.size(app.libraryBytes) + ")"
                }
                ActionButton {
                    glyph: "settings"
                    flat: true
                    Accessible.name: I18n.t("Ajustes")
                    onClicked: settings.show(0)
                    ToolTip.visible: hovered
                    ToolTip.delay: 450
                    ToolTip.text: I18n.t("Ajustes")
                }
                ActionButton {
                    glyph: "close"
                    flat: true
                    Accessible.name: I18n.t("Cerrar")
                    onClicked: app.close()
                    ToolTip.visible: hovered
                    ToolTip.delay: 450
                    ToolTip.text: app.recording ? I18n.t("Cerrar y seguir capturando") : I18n.t("Cerrar")
                }
            }
        }
        ListView {
            id: gameRow
            objectName: "games"
            anchors {
                top: bar.bottom
                left: parent.left
                right: parent.right
                leftMargin: library.pad
                rightMargin: library.pad
            }
            height: app.games.length ? 40 : 0
            visible: app.games.length > 0
            orientation: ListView.Horizontal
            spacing: 6
            clip: true
            boundsBehavior: Flickable.StopAtBounds
            model: app.games.length ? [{
                    name: "",
                    cover: "",
                    count: app.paged.length
                }].concat(app.games) : []
            delegate: AbstractButton {
                id: chip
                required property var modelData
                readonly property bool current: app.game === modelData.name
                implicitHeight: 30
                implicitWidth: chipRow.implicitWidth + 20
                hoverEnabled: true
                focusPolicy: Qt.StrongFocus
                Accessible.name: modelData.name || I18n.t("Todos los juegos")
                onClicked: {
                    app.game = modelData.name;
                    list.positionViewAtBeginning();
                }
                background: Rectangle {
                    radius: Theme.radius
                    color: chip.current ? Theme.raised : chip.hovered ? Theme.alpha(Theme.text, 0.12) : "transparent"
                    border.width: chip.visualFocus ? 2 : chip.current ? 0 : 1
                    border.color: chip.visualFocus ? Theme.marker : Theme.line
                }
                contentItem: Item {
                    Row {
                        id: chipRow
                        anchors.centerIn: parent
                        spacing: 7
                        Thumb {
                            visible: !!chip.modelData.cover
                            anchors.verticalCenter: parent.verticalCenter
                            width: 30
                            height: 14
                            radius: 3
                            source: chip.modelData.cover
                            sourceSize.width: 92
                        }
                        Icon {
                            visible: !chip.modelData.cover
                            anchors.verticalCenter: parent.verticalCenter
                            name: chip.modelData.name ? "gamepad" : "layers"
                            size: 15
                            color: chip.current ? Theme.text : Theme.muted
                        }
                        Labelx {
                            anchors.verticalCenter: parent.verticalCenter
                            text: chip.modelData.name || I18n.t("Todos")
                            font.pixelSize: 13
                            font.weight: Font.Medium
                            color: chip.current || chip.hovered ? Theme.text : Theme.muted
                        }
                        Labelx {
                            anchors.verticalCenter: parent.verticalCenter
                            numeric: true
                            text: chip.modelData.count
                            font.pixelSize: Theme.small
                            color: Theme.faint
                        }
                    }
                }
                HoverHandler {
                    cursorShape: Qt.PointingHandCursor
                }
            }
        }
        ListView {
            id: list
            anchors {
                top: gameRow.bottom
                bottom: status.top
                left: parent.left
                right: parent.right
                leftMargin: library.pad
                rightMargin: library.pad
                topMargin: 8
            }
            readonly property int gap: 20
            readonly property int columns: Math.max(2, Math.floor((width + gap) / (250 + gap)))
            readonly property real tileWidth: Math.floor((width - gap * (columns - 1)) / columns)
            clip: true
            model: app.groups
            boundsBehavior: Flickable.StopAtBounds
            ScrollBar.vertical: Scroller {
                parent: list.parent
                anchors.top: list.top
                anchors.bottom: list.bottom
                anchors.left: list.right
                anchors.leftMargin: 6
            }
            delegate: Column {
                id: group
                required property var modelData
                width: list.width
                spacing: 14
                bottomPadding: 30
                Labelx {
                    text: group.modelData.label
                    font.pixelSize: 13
                    font.weight: Font.Medium
                    color: Theme.muted
                }
                Flow {
                    width: parent.width
                    spacing: list.gap
                    Repeater {
                        model: group.modelData.items
                        ClipTile {
                            host: app
                            width: list.tileWidth
                        }
                    }
                }
            }
        }
        ColumnLayout {
            id: blank
            visible: !app.shown.length
            anchors.centerIn: list
            anchors.verticalCenterOffset: -20
            width: Math.min(440, list.width)
            spacing: 0
            readonly property bool clipsPage: app.page === 0 && !app.query
            readonly property bool shotsPage: app.page === 1 && !app.query
            Keycap {
                visible: app.initData.hyprland && !app.scanning && (blank.clipsPage || blank.shotsPage)
                Layout.alignment: Qt.AlignHCenter
                Layout.bottomMargin: 26
                large: true
                label: blank.shotsPage ? app.shotKey : app.saveKey
                dim: blank.clipsPage && !app.recording
            }
            Icon {
                visible: !app.scanning && !blank.clipsPage && !blank.shotsPage
                Layout.alignment: Qt.AlignHCenter
                Layout.bottomMargin: 18
                name: app.query ? "search" : "heart"
                size: 34
                stroke: 1.3
                color: Theme.faint
            }
            Labelx {
                Layout.fillWidth: true
                horizontalAlignment: Text.AlignHCenter
                font.pixelSize: Theme.heading
                font.weight: Font.Medium
                wrapMode: Text.WordWrap
                text: app.emptyTitle()
            }
            Labelx {
                visible: !app.scanning
                Layout.fillWidth: true
                Layout.topMargin: 10
                horizontalAlignment: Text.AlignHCenter
                wrapMode: Text.WordWrap
                elide: Text.ElideNone
                lineHeight: 1.2
                color: Theme.muted
                text: app.emptyHint()
            }
        }
        Rectangle {
            id: status
            anchors {
                left: parent.left
                right: parent.right
                bottom: parent.bottom
            }
            height: 64
            color: Theme.bg
            Rectangle {
                width: parent.width
                height: 1
                color: Theme.line
            }
            RowLayout {
                objectName: "selection-bar"
                visible: app.pickedCount > 0
                anchors {
                    fill: parent
                    leftMargin: library.pad
                    rightMargin: library.pad
                }
                spacing: 8
                ActionButton {
                    flat: true
                    glyph: "close"
                    Accessible.name: I18n.t("Cancelar la selección")
                    onClicked: app.picked = {}
                }
                Labelx {
                    text: app.pickedCount === 1 ? I18n.t("1 seleccionado") : app.pickedCount + I18n.t(" seleccionados")
                    font.weight: Font.Medium
                    Layout.rightMargin: 6
                }
                ActionButton {
                    flat: true
                    text: I18n.t("Seleccionar todo")
                    keyHint: "Ctrl + A"
                    visible: app.pickedCount < app.shown.length
                    onClicked: app.pickAll()
                }
                Item {
                    Layout.fillWidth: true
                }
                ActionButton {
                    readonly property bool allFav: app.pickedClips.every(c => c.fav)
                    flat: true
                    glyph: "heart"
                    filledGlyph: allFav
                    text: allFav ? I18n.t("Quitar de favoritos") : I18n.t("Favoritos")
                    onClicked: app.favorite(app.pickedClips, !allFav)
                }
                ActionButton {
                    flat: true
                    glyph: "copy"
                    text: I18n.t("Copiar")
                    onClicked: app.copyFiles(app.pickedClips)
                }
                ActionButton {
                    objectName: "trash-picked"
                    glyph: "trash"
                    text: I18n.t("Mover a la papelera")
                    enabled: !app.working
                    onClicked: app.trash(app.pickedClips)
                }
            }
            RowLayout {
                visible: app.pickedCount === 0
                anchors {
                    fill: parent
                    leftMargin: library.pad
                    rightMargin: library.pad
                }
                spacing: 14
                Item {
                    Layout.preferredWidth: 14
                    Layout.preferredHeight: 14
                    Rectangle {
                        id: glow
                        anchors.centerIn: parent
                        width: 26
                        height: 26
                        radius: 13
                        color: Theme.tally
                        opacity: 0
                        visible: app.recording
                        SequentialAnimation on opacity {
                            running: app.recording && app.visible
                            loops: Animation.Infinite
                            NumberAnimation {
                                from: 0
                                to: 0.28
                                duration: 900
                                easing.type: Easing.InOutSine
                            }
                            NumberAnimation {
                                from: 0.28
                                to: 0
                                duration: 900
                                easing.type: Easing.InOutSine
                            }
                        }
                    }
                    Rectangle {
                        anchors.centerIn: parent
                        width: 12
                        height: 12
                        radius: 6
                        color: app.recording ? Theme.tally : app.pending ? Theme.marker : "transparent"
                        border.width: app.recording || app.pending ? 0 : 1.5
                        border.color: Theme.faint
                    }
                }
                ColumnLayout {
                    spacing: 2
                    Layout.preferredWidth: 225
                    Layout.minimumWidth: 140
                    Labelx {
                        text: app.recording ? I18n.t("Grabando") : app.pending ? (app.initData.x11 ? I18n.t("Iniciando captura…") : I18n.t("Esperando la pantalla")) : I18n.t("Captura apagada")
                        font.weight: Font.Medium
                    }
                    Labelx {
                        Layout.fillWidth: true
                        text: app.recording ? I18n.t("Repetición de ") + app.span(app.opts.seconds) : app.pending ? (app.initData.x11 ? app.opts.x11Monitor || I18n.t("Primera pantalla") : I18n.t("Elige un monitor")) : I18n.t("Actívala para poder guardar clips")
                        font.pixelSize: Theme.small
                        color: Theme.muted
                    }
                }
                ActionButton {
                    flat: true
                    enabled: app.recording && !app.working
                    keyHint: app.saveKey
                    glyph: app.saveKey ? "" : "film"
                    text: app.working ? I18n.t("Guardando…") : app.width >= 1100 ? I18n.t("Guardar clip") : ""
                    Accessible.name: I18n.t("Guardar clip")
                    onClicked: app.save()
                    ToolTip.visible: hovered && !text
                    ToolTip.delay: 450
                    ToolTip.text: I18n.t("Guardar clip")
                }
                ActionButton {
                    flat: true
                    keyHint: app.shotKey
                    glyph: app.shotKey ? "" : "camera"
                    enabled: !app.takingShot
                    text: app.width >= 1100 ? I18n.t("Captura de pantalla") : ""
                    Accessible.name: I18n.t("Captura de pantalla")
                    onClicked: {
                        app.takingShot = true;
                        app.run("shot");
                    }
                    ToolTip.visible: hovered
                    ToolTip.delay: 450
                    ToolTip.text: I18n.t("Capturar pantalla")
                }
                Item {
                    Layout.fillWidth: true
                }
                ActionButton {
                    flat: true
                    glyph: app.opts.audio.input !== "none" ? "mic" : app.opts.audio.output === "none" ? "muted" : "speaker"
                    text: app.opts.size.split("x")[1] + "p  " + app.opts.fps + " FPS" + (app.width >= 1170 ? "  " + (app.opts.mbps || app.autoRate(app.opts)) + " Mbps" : "")
                    onClicked: settings.show(0)
                    ToolTip.visible: hovered
                    ToolTip.delay: 450
                    ToolTip.text: I18n.t("Ajustes de captura y audio")
                }
                ActionButton {
                    Layout.minimumWidth: 148
                    primary: !app.recording && !app.pending
                    glyph: app.recording || app.pending ? "stop" : "record"
                    filledGlyph: true
                    text: app.pending ? I18n.t("Cancelar") : app.recording ? I18n.t("Detener") : I18n.t("Activar captura")
                    onClicked: app.toggle()
                }
            }
        }
        DropArea {
            id: drop
            anchors.fill: parent
            enabled: !app.working && !settings.opened
            onEntered: e => {
                e.accepted = e.hasUrls && e.urls.length === 1 && !e.urls[0].toString().startsWith(app.initData.folder + "/");
            }
            onDropped: e => {
                if (e.hasUrls && e.urls.length === 1) {
                    app.working = true;
                    app.run("import", e.urls[0].toString());
                    e.acceptProposedAction();
                }
            }
            Rectangle {
                anchors.fill: parent
                anchors.margins: 12
                visible: drop.containsDrag
                color: Theme.alpha(Theme.bg, 0.94)
                radius: 14
                border.color: Theme.marker
                border.width: 2
                Labelx {
                    anchors.centerIn: parent
                    text: I18n.t("Suelta para importar a la biblioteca")
                    font.pixelSize: Theme.heading
                    font.weight: Font.Medium
                }
            }
        }
    }
    Loader {
        id: editor
        anchors.fill: parent
        sourceComponent: !app.selected ? null : app.selected.kind === "image" ? viewer : trimmer
    }
    Component {
        id: trimmer
        Editor {
            host: app
        }
    }
    Component {
        id: viewer
        Viewer {
            host: app
        }
    }
    SettingsSheet {
        id: settings
        host: app
    }
    component MenuEntry: MenuItem {
        id: entry
        property string glyph
        property bool danger: false
        implicitHeight: 34
        implicitWidth: 230
        leftPadding: 12
        rightPadding: 12
        contentItem: Row {
            spacing: 10
            Icon {
                anchors.verticalCenter: parent.verticalCenter
                name: entry.glyph
                size: 16
                color: entry.danger && entry.highlighted ? Theme.tally : entry.highlighted ? Theme.text : Theme.muted
            }
            Labelx {
                anchors.verticalCenter: parent.verticalCenter
                text: entry.text
                font.pixelSize: 13
                color: entry.danger && entry.highlighted ? Theme.tally : Theme.text
            }
        }
        background: Rectangle {
            radius: 6
            color: entry.highlighted ? Theme.hover : "transparent"
        }
    }
    Menu {
        id: actions
        objectName: "clip-menu"
        readonly property var item: app.target && app.target.length === 1 ? app.target[0] : null
        padding: 5
        background: Rectangle {
            implicitWidth: 230
            radius: 10
            color: Theme.lift
            border.color: Theme.alpha(Theme.text, 0.08)
        }
        MenuEntry {
            visible: !app.selected
            height: visible ? implicitHeight : 0
            glyph: actions.item && actions.item.kind === "image" ? "image" : "play"
            text: I18n.t("Abrir")
            onTriggered: app.selected = actions.item
        }
        MenuEntry {
            glyph: "pencil"
            text: I18n.t("Renombrar…")
            onTriggered: app.rename(actions.item)
        }
        MenuEntry {
            glyph: "heart"
            text: actions.item && actions.item.fav ? I18n.t("Quitar de favoritos") : I18n.t("Añadir a favoritos")
            onTriggered: app.favorite([actions.item], !actions.item.fav)
        }
        MenuEntry {
            glyph: "copy"
            text: I18n.t("Copiar archivo")
            onTriggered: app.copyFiles([actions.item])
        }
        MenuEntry {
            visible: !app.selected
            height: visible ? implicitHeight : 0
            glyph: "check"
            text: I18n.t("Seleccionar")
            onTriggered: app.pick(actions.item)
        }
        MenuEntry {
            glyph: "folder"
            text: I18n.t("Abrir la carpeta")
            onTriggered: app.reveal()
        }
        MenuSeparator {
            contentItem: Rectangle {
                implicitHeight: 1
                color: Theme.alpha(Theme.text, 0.12)
            }
        }
        MenuEntry {
            glyph: "trash"
            danger: true
            text: I18n.t("Mover a la papelera")
            onTriggered: app.trash([actions.item])
        }
    }
    SmallDialog {
        id: bin
        objectName: "trash-dialog"
        title: app.target ? I18n.t("¿Mover %1 a la papelera?", app.target.length === 1 ? "«" + app.label(app.target[0]) + "»" : app.things(app.target)) : ""
        body: I18n.t("Puedes recuperar los archivos hasta que vacíes la papelera.")
        action: I18n.t("Mover a la papelera")
        onConfirmed: {
            app.working = true;
            app.run("trash", {
                paths: app.target.map(c => c.path)
            });
        }
    }
    SmallDialog {
        id: renamer
        title: I18n.t("Renombrar")
        action: I18n.t("Renombrar")
        ready: newName.text.trim().length > 0 && !/[\/]/.test(newName.text)
        onConfirmed: app.run("rename", {
            path: app.target[0].path,
            name: newName.text.trim()
        })
        TextField {
            id: newName
            Layout.fillWidth: true
            color: Theme.text
            selectionColor: Theme.marker
            selectedTextColor: Theme.ink
            font.family: Theme.family
            font.pixelSize: 14
            selectByMouse: true
            maximumLength: 120
            leftPadding: 12
            rightPadding: 12
            topPadding: 9
            bottomPadding: 9
            background: Rectangle {
                radius: Theme.radius
                color: Theme.sunk
                border.color: newName.activeFocus ? Theme.marker : Theme.line
            }
            Keys.onReturnPressed: renamer.accept()
            Keys.onEnterPressed: renamer.accept()
        }
        Labelx {
            Layout.fillWidth: true
            visible: /[\/]/.test(newName.text)
            text: I18n.t("El nombre no puede llevar barras.")
            color: Theme.marker
            font.pixelSize: Theme.small
        }
    }
    Popup {
        id: toast
        x: (app.width - width) / 2
        y: app.height - height - 84
        modal: false
        focus: false
        padding: 0
        enter: Transition {
            NumberAnimation {
                property: "opacity"
                from: 0
                to: 1
                duration: 140
            }
        }
        exit: Transition {
            NumberAnimation {
                property: "opacity"
                from: 1
                to: 0
                duration: 180
            }
        }
        background: Rectangle {
            radius: 10
            color: Theme.lift
        }
        contentItem: Labelx {
            id: message
            leftPadding: 16
            rightPadding: 16
            topPadding: 10
            bottomPadding: 10
            font.pixelSize: 13
            font.weight: Font.Medium
        }
    }
    Timer {
        id: hide
        interval: 3400
        onTriggered: toast.close()
    }
}
