pragma Singleton
import QtQuick

QtObject {
    // Solo cambia la paleta. La galería y el reproductor siguen montados
    // durante la vista previa, incluso si hay un vídeo a medio recortar.
    property var appearance: ({theme: "classic", custom: null})
    readonly property var presets: ({
        classic: {bg:"#1b1c1f", sunk:"#141518", raised:"#232428", hover:"#2b2c31", lift:"#35363c", line:"#35363c", text:"#ecebe8", muted:"#a8a9ae", faint:"#84858c", paper:"#ecebe8", ink:"#161719", tally:"#f0483e", marker:"#e8c25a", radius:8},
        day: {bg:"#f4f3ef", sunk:"#e7e5df", raised:"#ffffff", hover:"#eeece6", lift:"#dad8d1", line:"#d6d4ce", text:"#202221", muted:"#535a59", faint:"#6c716f", paper:"#222827", ink:"#ffffff", tally:"#c83428", marker:"#006f66", radius:7},
        ocean: {bg:"#101921", sunk:"#0a1219", raised:"#192733", hover:"#223544", lift:"#30495b", line:"#334856", text:"#e5f3fc", muted:"#a4bdcb", faint:"#809cab", paper:"#9de8d9", ink:"#0a2124", tally:"#ff716f", marker:"#67e0ce", radius:10},
        plum: {bg:"#1f1925", sunk:"#17121c", raised:"#2a2333", hover:"#362c40", lift:"#493b55", line:"#47384e", text:"#f6edf9", muted:"#c4b4cc", faint:"#a18fae", paper:"#f1d4ff", ink:"#26172c", tally:"#ff736c", marker:"#eda8d9", radius:12}
    })
    readonly property var colors: appearance.theme === "custom" && appearance.custom ? appearance.custom : presets[appearance.theme] || presets.classic
    readonly property color bg: colors.bg
    readonly property color sunk: colors.sunk
    readonly property color raised: colors.raised
    readonly property color hover: colors.hover
    readonly property color lift: colors.lift
    readonly property color line: colors.line
    readonly property color text: colors.text
    readonly property color muted: colors.muted
    readonly property color faint: colors.faint
    readonly property color paper: colors.paper
    readonly property color ink: colors.ink
    readonly property color tally: colors.tally
    readonly property color marker: colors.marker
    readonly property int radius: colors.radius
    readonly property string family: Qt.fontFamilies().indexOf("Fira Sans") >= 0 ? "Fira Sans" : ""
    readonly property int small: 12
    readonly property int body: 14
    readonly property int title: 16
    readonly property int heading: 22
    function alpha(c, a) {
        return Qt.rgba(c.r, c.g, c.b, a);
    }
}
