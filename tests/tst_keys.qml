import QtQuick
import QtTest
import "../ui"

Item {
    width: 400
    height: 120
    KeyCapture {
        id: cap
        property var last: null
        onPicked: v => {
            last = v;
            value = v;
        }
    }
    TestCase {
        name: "Keys"
        when: windowShown
        function pick(key, modifiers) {
            mouseClick(cap);
            verify(cap.listening);
            keyClick(key, modifiers || Qt.NoModifier);
            verify(!cap.listening);
            return cap.last;
        }
        function test_named_keys() {
            compare(pick(Qt.Key_F8).bind, "F8");
            compare(pick(Qt.Key_Print, Qt.MetaModifier).bind, "SUPER + Print");
            compare(cap.last.label, "Super + Impr Pant");
            compare(pick(Qt.Key_K, Qt.ControlModifier | Qt.ShiftModifier).bind, "CTRL + SHIFT + K");
            compare(pick(Qt.Key_5, Qt.KeypadModifier).bind, "KP_5");
            compare(pick(Qt.Key_F13).bind, "F13");
            compare(pick(Qt.Key_MediaPlay).label, "Reproducir");
        }
        function test_escape_cancels() {
            cap.value = {
                bind: "F9",
                label: "F9"
            };
            cap.last = null;
            mouseClick(cap);
            keyClick(Qt.Key_Escape);
            verify(!cap.listening);
            compare(cap.last, null);
            compare(cap.value.bind, "F9");
        }
        function test_side_mouse_button() {
            mouseClick(cap);
            mousePress(cap, 10, 10, Qt.BackButton);
            compare(cap.last.bind, "mouse:275");
            mouseRelease(cap, 10, 10, Qt.BackButton);
        }
    }
}
