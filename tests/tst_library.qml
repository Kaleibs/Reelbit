pragma ComponentBehavior: Bound
import QtQuick
import QtTest
import "../ui"

// Usamos una ventana simulada para probar la tarjeta y el editor.
Item {
    id: root
    width: 1100
    height: 720
    QtObject {
        id: host
        property var picked: ({})
        readonly property int pickedCount: Object.keys(picked).length
        property var selected: null
        property bool working: false
        property var calls: []
        property var favored: null
        property var menued: null
        function label(c) {
            return c.name;
        }
        function duration(ms) {
            return Math.floor(ms / 1000) + " s";
        }
        function size(n) {
            return n + " B";
        }
        function edit(c) {
            return "Recorte";
        }
        function pick(c) {
            const copy = Object.assign({}, picked);
            if (copy[c.path])
                delete copy[c.path];
            else
                copy[c.path] = true;
            picked = copy;
        }
        function favorite(list, on) {
            favored = {
                files: list.map(c => c.file),
                on: on
            };
        }
        function menu(c) {
            menued = c;
        }
        function run(op, params) {
            calls = calls.concat([{
                    op: op,
                    params: params
                }]);
        }
        function notice(msg) {
        }
        function rename(c) {
        }
    }
    readonly property var clip: ({
            id: "a",
            name: "Replay",
            file: "Replay.mp4",
            kind: "video",
            path: "/v/Replay.mp4",
            url: "",
            thumb: "",
            size: 10,
            ms: 30000,
            res: 1080,
            tracks: 2,
            trackNames: ["Juego", "Micrófono"],
            fav: false,
            game: {
                name: "Deadlock",
                appid: null
            }
        })
    ClipTile {
        id: tile
        width: 280
        host: host
        modelData: root.clip
    }
    Loader {
        id: editorLoader
        active: false
        y: 300
        width: 1100
        height: 700
        sourceComponent: Editor {
            host: host
        }
    }
    TestCase {
        name: "Library"
        when: windowShown
        function init() {
            host.picked = {};
            host.selected = null;
            host.calls = [];
        }
        function test_click_opens_and_ctrl_click_selects() {
            mouseClick(tile, 140, 60);
            compare(host.selected, root.clip);
            host.selected = null;
            mouseClick(tile, 140, 60, Qt.LeftButton, Qt.ControlModifier);
            verify(host.picked[root.clip.path]);
            compare(host.selected, null);
            // Con la selección activa basta un clic para quitar una tarjeta.
            mouseClick(tile, 140, 60);
            compare(host.pickedCount, 0);
        }
        function test_check_button_and_menu() {
            mouseMove(tile, 140, 60);
            const check = findChild(tile, "pick-Replay.mp4");
            verify(check);
            tryVerify(() => check.visible);
            mouseClick(check);
            verify(host.picked[root.clip.path]);
            mouseClick(tile, 140, 60, Qt.RightButton);
            compare(host.menued, root.clip);
        }
        function test_share_sends_choices() {
            host.selected = root.clip;
            editorLoader.active = true;
            const ed = editorLoader.item;
            verify(ed);
            compare(ed.tracks, 2);
            compare(ed.trackName(1), "Micrófono");
            ed.setVolume(1, 0.5);
            ed.sharing = true;
            ed.format = "vertical";
            ed.limit = 10;
            ed.crop = 0.25;
            ed.share();
            const call = host.calls.find(c => c.op === "export");
            verify(call);
            compare(call.params.format, "vertical");
            compare(call.params.limit, 10);
            compare(call.params.crop, 0.25);
            compare(call.params.volumes, [1, 0.5]);
            compare(call.params.copy, true);
            host.working = false;
            ed.format = "gif";
            ed.end = 25000;
            verify(ed.tooLong);
            host.calls = [];
            ed.share();
            compare(host.calls.length, 0);
            editorLoader.active = false;
        }
    }
}
