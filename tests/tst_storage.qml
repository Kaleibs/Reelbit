pragma ComponentBehavior: Bound
import QtQuick
import QtTest
import "../ui"

Item {
    id: root
    width: 620
    height: 230
    QtObject {
        id: host
        property real libraryBytes: 12000000000
        property real cacheBytes: 250000000
        property bool lowSpace: false
        property var disk: null
        function size(bytes) {
            return bytes / 1000000000 + " GB";
        }
    }
    StoragePanel {
        id: storage
        width: root.width
        host: host
        limit: 25
    }
    RateControl {
        id: rate
        width: root.width
        y: 145
        manual: 0
        automatic: 12
        maximum: 100
        seconds: 60
        available: -1
        onPicked: n => manual = n
    }
    TestCase {
        name: "Storage"
        when: windowShown
        function init() {
            rate.manual = 0;
            rate.automatic = 12;
            rate.seconds = 60;
            rate.available = -1;
        }
        function test_disk_and_cache() {
            const label = findChild(storage, "disk-space");
            compare(label.text, "Espacio no disponible");
            host.disk = {total: 500e9, used: 300e9, available: 180e9};
            compare(label.text, "180 GB libres de 500 GB");
            compare(findChild(storage, "data-total").text, "Datos de Reelbit   12.25 GB");
            compare(storage.remaining, 13e9);
            host.disk = {total: 500e9, used: 480e9, available: 0};
            compare(label.text, "0 GB libres de 500 GB");
            host.disk = null;
        }
        function test_slider_and_auto() {
            const s = findChild(rate, "rate-slider");
            compare(rate.estimate, 90);
            mouseClick(s, s.width / 2, s.height / 2);
            verify(rate.manual >= 50 && rate.manual <= 51);
            const chosen = rate.manual;
            rate.automatic = 6;
            compare(rate.mbps, chosen);
            s.forceActiveFocus();
            keyClick(Qt.Key_Right);
            compare(rate.mbps, chosen + 1);
            mouseClick(findChild(rate, "rate-auto"));
            compare(rate.manual, 0);
            compare(rate.mbps, 6);
            compare(s.value, 6);
            compare(rate.estimate, 45);
        }
        function test_small_disk() {
            verify(!rate.low);
            rate.available = 95e6;
            verify(!rate.low);
            rate.seconds = 120;
            verify(rate.low);
            rate.manual = 1;
            verify(!rate.low);
            rate.available = 0;
            verify(rate.low);
        }
    }
}
