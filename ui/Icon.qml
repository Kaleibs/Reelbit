import QtQuick
import QtQuick.Shapes
import "."

// Trazos en una cuadrícula de 24 px para poder cambiar el color y el tamaño con el tema.
Item {
    id: root
    property string name
    property color color: Theme.text
    property real size: 18
    property real stroke: 1.6
    property bool filled: false
    readonly property var paths: ({
            palette: "M12 3a9 9 0 1 0 0 18h1a2 2 0 0 0 1.6-3.2A2.4 2.4 0 0 1 16.5 14H18a3 3 0 0 0 3-3C21 6.6 16.8 3 12 3zM7 11h.2M10 7.5h.2M15 7.5h.2M17 10.5h.2",
            globe: "M21 12a9 9 0 1 1-18 0 9 9 0 1 1 18 0M3 12h18M12 3c-5 5-5 13 0 18 5-5 5-13 0-18",
            drive: "M3 14l2.8-8.3A2 2 0 0 1 7.7 4.5h8.6a2 2 0 0 1 1.9 1.2L21 14M5 12.5h14a2 2 0 0 1 2 2v3a2 2 0 0 1-2 2H5a2 2 0 0 1-2-2v-3a2 2 0 0 1 2-2zM6.5 16h.1M10 16h.1",
            search: "M10.5 4a6.5 6.5 0 1 0 0 13a6.5 6.5 0 1 0 0-13zM15.5 15.5L20 20",
            close: "M6.5 6.5L17.5 17.5M17.5 6.5L6.5 17.5",
            settings: "M4 7.5h8.5M17.5 7.5H20M4 16.5h2.5M11.5 16.5H20M15 5.5a2 2 0 1 0 0 4a2 2 0 1 0 0-4zM9 14.5a2 2 0 1 0 0 4a2 2 0 1 0 0-4z",
            play: "M8 6.2v11.6a.8.8 0 0 0 1.2.7l9.4-5.8a.8.8 0 0 0 0-1.4L9.2 5.5a.8.8 0 0 0-1.2.7z",
            pause: "M8.5 6v12M15.5 6v12",
            stop: "M7.5 7.5h9v9h-9z",
            record: "M12 7a5 5 0 1 0 0 10a5 5 0 1 0 0-10z",
            heart: "M19 14c1.5-1.5 3-3.2 3-5.5A5.5 5.5 0 0 0 16.5 3c-1.8 0-3 .5-4.5 2c-1.5-1.5-2.7-2-4.5-2A5.5 5.5 0 0 0 2 8.5c0 2.3 1.5 4 3 5.5l7 7z",
            folder: "M3.5 7.5a2 2 0 0 1 2-2h3.6l2 2h7.4a2 2 0 0 1 2 2v7.5a2 2 0 0 1-2 2h-13a2 2 0 0 1-2-2z",
            import: "M12 4v10M8 10l4 4l4-4M5 15.5V18a2 2 0 0 0 2 2h10a2 2 0 0 0 2-2v-2.5",
            plus: "M12 5v14M5 12h14",
            back: "M19 12H5M11 6l-6 6l6 6",
            left: "M14.5 6l-6 6l6 6",
            right: "M9.5 6l6 6l-6 6",
            refresh: "M20 12a8 8 0 1 1-2.34-5.66M20 4v4.5h-4.5",
            camera: "M4 8.5a2 2 0 0 1 2-2h2l1.5-2h5L16 6.5h2a2 2 0 0 1 2 2V17a2 2 0 0 1-2 2H6a2 2 0 0 1-2-2zM12 9.5a3.5 3.5 0 1 0 0 7a3.5 3.5 0 1 0 0-7z",
            mic: "M12 3.5a2.75 2.75 0 0 0-2.75 2.75v5.5a2.75 2.75 0 0 0 5.5 0v-5.5A2.75 2.75 0 0 0 12 3.5zM6.5 11.5a5.5 5.5 0 0 0 11 0M12 17v3.5",
            speaker: "M4.5 9.5h3l4.5-4v13l-4.5-4h-3zM15.5 9a4 4 0 0 1 0 6M18 6.5a7.5 7.5 0 0 1 0 11",
            muted: "M4.5 9.5h3l4.5-4v13l-4.5-4h-3zM16 9.5l5 5M21 9.5l-5 5",
            keyboard: "M3.5 7a1.5 1.5 0 0 1 1.5-1.5h14A1.5 1.5 0 0 1 20.5 7v10a1.5 1.5 0 0 1-1.5 1.5H5A1.5 1.5 0 0 1 3.5 17zM7 9.5h2M11 9.5h2M15 9.5h2M7 12.5h2M11 12.5h2M15 12.5h2M8.5 15.5h7",
            film: "M4.5 5.5h15v13h-15zM8 5.5v13M16 5.5v13M4.5 9h3.5M4.5 15h3.5M16 9h3.5M16 15h3.5",
            image: "M4.5 5.5h15v13h-15zM4.5 15.5l4-4l3.5 3.5l2-2l5.5 5.5M15 8a1.3 1.3 0 1 0 0 2.6a1.3 1.3 0 1 0 0-2.6z",
            copy: "M9 9h10.5v10.5H9zM15 9V4.5H4.5V15H9",
            cut: "M7 4.5a2.5 2.5 0 1 0 0 5a2.5 2.5 0 1 0 0-5zM7 14.5a2.5 2.5 0 1 0 0 5a2.5 2.5 0 1 0 0-5zM9.2 8.3L20 17M9.2 15.7L20 7",
            check: "M5 12.5l4.5 4.5L19 7.5",
            wave: "M3 12h3l2-5l3.5 10l3-8l2 4h4.5",
            trash: "M4.5 7h15M9.5 7V4.5h5V7M6.5 7l1 12.5h9l1-12.5M10 10.5v6M14 10.5v6",
            pencil: "M14.5 6l3.5 3.5M5 19l1-4.5l9.6-9.6a1.4 1.4 0 0 1 2 0l1.5 1.5a1.4 1.4 0 0 1 0 2L9.5 18z",
            share: "M12 14.5V4M8 8l4-4l4 4M5 12.5V18a2 2 0 0 0 2 2h10a2 2 0 0 0 2-2v-5.5",
            more: "M5 12h.01M12 12h.01M19 12h.01",
            gamepad: "M7.5 8h9a4 4 0 0 1 3.9 3.2l.8 3.9a2.3 2.3 0 0 1-4 1.9L15.5 15h-7l-1.7 2a2.3 2.3 0 0 1-4-1.9l.8-3.9A4 4 0 0 1 7.5 8zM8 10.5v3M6.5 12h3M15.5 11h.01M17 13h.01",
            layers: "M12 4.5l8 4l-8 4l-8-4zM4 12.5l8 4l8-4M4 16.5l8 4l8-4",
            phone: "M8.5 3.5h7a1.5 1.5 0 0 1 1.5 1.5v14a1.5 1.5 0 0 1-1.5 1.5h-7A1.5 1.5 0 0 1 7 19V5a1.5 1.5 0 0 1 1.5-1.5zM11 17.5h2"
        })
    implicitWidth: size
    implicitHeight: size
    Shape {
        width: 24
        height: 24
        anchors.centerIn: parent
        scale: root.size / 24
        preferredRendererType: Shape.CurveRenderer
        ShapePath {
            strokeColor: root.color
            strokeWidth: root.stroke * 24 / root.size
            fillColor: root.filled ? root.color : "transparent"
            capStyle: ShapePath.RoundCap
            joinStyle: ShapePath.RoundJoin
            PathSvg {
                path: root.paths[root.name] || ""
            }
        }
    }
}
