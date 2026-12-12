import QtQuick
import QtTest
import "../ui"

Item {
    width: 760
    height: 560
    AudioPanel {
        id: panel
        anchors.fill: parent
        audio: ({
                output: "default",
                input: "none",
                outputs: [],
                inputs: [],
                levels: {},
                denoise: [],
                strength: 1
            })
        devices: ({
                outputs: [
                    {
                        name: "A",
                        id: "a",
                        defaultDevice: true
                    },
                    {
                        name: "B",
                        id: "b"
                    }
                ],
                inputs: [
                    {
                        name: "M",
                        id: "m",
                        defaultDevice: true
                    },
                    {
                        name: "N",
                        id: "n"
                    }
                ],
                denoise: true
            })
        fetching: false
        onChange: selection => audio = selection
    }
    TestCase {
        name: "Audio"
        when: windowShown
        function item(name) {
            const found = findChild(panel, name);
            verify(found, name);
            return found;
        }
        function test_selection() {
            mouseClick(item("input-m"));
            compare(panel.audio.input, "selected");
            compare(panel.audio.inputs.join(","), "m");
            mouseClick(item("input-n"));
            compare(panel.audio.inputs.join(","), "m,n");
            mouseClick(item("output-b"));
            compare(panel.audio.outputs.join(","), "a,b");
            mouseClick(item("output-a"));
            compare(panel.audio.outputs.join(","), "b");
            mouseClick(item("output-b"));
            compare(panel.audio.output, "none");
        }
        function test_volume_and_noise() {
            panel.audio = {
                output: "selected",
                outputs: ["a"],
                input: "selected",
                inputs: ["m"],
                levels: {},
                denoise: [],
                strength: 1
            };
            const dial = item("level-a");
            mouseDrag(dial, dial.width / 2, dial.height / 2, 0, -40);
            verify(panel.audio.levels.a > 1, "arrastrar hacia arriba sube el volumen");
            mouseDoubleClickSequence(dial);
            compare(panel.audio.levels.a, undefined);
            dial.forceActiveFocus();
            keyClick(Qt.Key_Down);
            compare(panel.audio.levels.a, 0.95);
            const noise = item("denoise-m");
            verify(noise.enabled);
            mouseClick(noise);
            compare(panel.audio.denoise.join(","), "m");
            mouseClick(noise);
            compare(panel.audio.denoise.length, 0);
            verify(!item("denoise-n").enabled, "solo los micrófonos elegidos");
        }
    }
}
