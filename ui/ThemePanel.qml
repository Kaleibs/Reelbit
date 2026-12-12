pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import QtQuick.Controls.Basic
import QtQuick.Dialogs
import "."

Flickable {
    id: panel
    required property var appearance
    signal change(var patch)
    signal transfer(string operation, var data)
    property string status: ""
    property bool busy: false
    property string editing: ""
    clip: true
    boundsBehavior: Flickable.StopAtBounds
    contentHeight: body.implicitHeight
    ScrollBar.vertical: Scroller {}
    // Editar un tema de fábrica crea una copia. Así siempre queda un
    // punto de partida al que volver sin perder la última paleta personal.
    function customize(patch) {
        status = "";
        change({theme: "custom", custom: Object.assign({}, Theme.colors, patch)});
    }
    function finished(op, result, error) {
        busy = false;
        contentY = Math.max(0, contentHeight - height);
        if (error) {
            status = I18n.error(error);
            return;
        }
        if (op === "importTheme")
            change({theme: "custom", custom: result});
        status = op === "importTheme" ? I18n.t("Tema importado. Guarda para conservarlo.") : I18n.t("Tema exportado.");
    }
    FileDialog {
        id: file
        nameFilters: ["CSS (*.css *.CSS)"]
        defaultSuffix: "css"
        title: fileMode === FileDialog.OpenFile ? I18n.t("Importar CSS") : I18n.t("Exportar CSS")
        onAccepted: {
            panel.busy = true;
            panel.transfer(fileMode === FileDialog.OpenFile ? "importTheme" : "exportTheme",
                           {url: selectedFile.toString(), palette: Theme.colors});
        }
    }
    ColorDialog {
        id: picker
        title: "--" + panel.editing
        onAccepted: panel.customize({[panel.editing]: selectedColor.toString()})
    }
    ColumnLayout {
        id: body
        width: panel.width - (panel.contentHeight > panel.height ? 14 : 0)
        spacing: 14
        RowLayout {
            Layout.fillWidth: true
            spacing: 8
            Repeater {
                model: [["classic", I18n.t("Original")], ["day", I18n.t("Claro")], ["ocean", I18n.t("Océano")], ["plum", I18n.t("Ciruela")], ["custom", I18n.t("Personal")]]
                AbstractButton {
                    id: swatch
                    required property var modelData
                    readonly property string key: modelData[0]
                    readonly property bool chosen: key === panel.appearance.theme
                    readonly property var paletteData: Theme.presets[key] || panel.appearance.custom || Theme.colors
                    objectName: "theme-" + key
                    Layout.fillWidth: true
                    Layout.preferredWidth: 1
                    implicitHeight: 84
                    hoverEnabled: true
                    Accessible.name: modelData[1]
                    Accessible.role: Accessible.RadioButton
                    Accessible.checked: chosen
                    onClicked: {
                        panel.status = "";
                        if (key === "custom" && !panel.appearance.custom)
                            panel.customize({});
                        else
                            panel.change({theme: key});
                    }
                    background: Rectangle {
                        radius: Theme.radius
                        color: swatch.paletteData.bg
                        border.color: swatch.chosen || swatch.visualFocus ? Theme.marker : swatch.hovered ? Theme.muted : Theme.line
                        border.width: swatch.chosen ? 2 : 1
                    }
                    contentItem: ColumnLayout {
                        spacing: 6
                        Row {
                            Layout.alignment: Qt.AlignHCenter
                            Layout.topMargin: 8
                            spacing: -3
                            Repeater {
                                model: ["lift", "muted", "paper", "marker"]
                                Rectangle {
                                    required property string modelData
                                    width: 18
                                    height: 18
                                    radius: 9
                                    color: swatch.paletteData[modelData]
                                    border.color: swatch.paletteData.bg
                                }
                            }
                        }
                        Labelx {
                            Layout.alignment: Qt.AlignHCenter
                            Layout.bottomMargin: 6
                            font.pixelSize: 13
                            color: swatch.paletteData.text
                            text: swatch.modelData[1]
                        }
                    }
                    HoverHandler { cursorShape: Qt.PointingHandCursor }
                }
            }
        }
        RowLayout {
            Layout.fillWidth: true
            Labelx {
                Layout.fillWidth: true
                text: I18n.t("Paleta")
                font.weight: Font.DemiBold
            }
            ActionButton {
                text: I18n.t("Importar CSS")
                glyph: "import"
                flat: true
                enabled: !panel.busy
                onClicked: { file.fileMode = FileDialog.OpenFile; file.open(); }
            }
            ActionButton {
                text: I18n.t("Exportar CSS")
                glyph: "share"
                flat: true
                enabled: !panel.busy
                onClicked: { file.fileMode = FileDialog.SaveFile; file.open(); }
            }
        }
        GridLayout {
            Layout.fillWidth: true
            columns: 3
            uniformCellWidths: true
            rowSpacing: 5
            columnSpacing: 8
            Repeater {
                model: [["bg", I18n.t("Fondo")], ["raised", I18n.t("Paneles")], ["sunk", I18n.t("Campos")],
                        ["text", I18n.t("Texto")], ["muted", I18n.t("Secundario")], ["faint", I18n.t("Atenuado")],
                        ["hover", I18n.t("Al pasar")], ["lift", I18n.t("Selección")], ["line", I18n.t("Bordes")],
                        ["paper", I18n.t("Botón")], ["ink", I18n.t("Texto de botón")], ["marker", I18n.t("Acento")],
                        ["tally", I18n.t("Grabación")]]
                AbstractButton {
                    id: chip
                    required property var modelData
                    readonly property string key: modelData[0]
                    objectName: "color-" + key
                    Layout.fillWidth: true
                    Layout.preferredWidth: (body.width - 16) / 3
                    implicitHeight: 32
                    hoverEnabled: true
                    Accessible.name: modelData[1] + " " + Theme.colors[key]
                    ToolTip.visible: hovered
                    ToolTip.delay: 350
                    ToolTip.text: "--" + key + ": " + Theme.colors[key]
                    background: Rectangle {
                        color: chip.hovered ? Theme.hover : Theme.sunk
                        radius: Theme.radius
                        border.color: chip.visualFocus ? Theme.marker : Theme.line
                    }
                    contentItem: RowLayout {
                        spacing: 8
                        Rectangle {
                            Layout.leftMargin: 7
                            implicitWidth: 17
                            implicitHeight: 17
                            radius: 4
                            color: Theme.colors[chip.key]
                            border.color: Theme.alpha(Theme.text, 0.24)
                        }
                        Labelx {
                            Layout.fillWidth: true
                            text: chip.modelData[1]
                            font.pixelSize: 13
                        }
                    }
                    onClicked: {
                        panel.editing = key;
                        picker.selectedColor = Theme.colors[key];
                        picker.open();
                    }
                    HoverHandler { cursorShape: Qt.PointingHandCursor }
                }
            }
            RowLayout {
                Layout.columnSpan: 2
                Layout.preferredWidth: (body.width - 16) * 2 / 3 + 8
                Layout.fillWidth: true
                Labelx {
                    text: I18n.t("Esquinas")
                    font.pixelSize: 13
                }
                Slider {
                    objectName: "corner-radius"
                    Layout.fillWidth: true
                    from: 0
                    to: 16
                    stepSize: 1
                    snapMode: Slider.SnapAlways
                    value: Theme.radius
                    Accessible.name: I18n.t("Esquinas")
                    onMoved: panel.customize({radius: Math.round(value)})
                }
                Labelx {
                    text: Theme.radius + " px"
                    font.pixelSize: 13
                }
            }
        }
        Labelx {
            Layout.fillWidth: true
            wrapMode: Text.WordWrap
            elide: Text.ElideNone
            font.pixelSize: Theme.small
            color: panel.status ? Theme.marker : Theme.muted
            text: panel.status || I18n.t("Pulsa un color para editarlo. Exporta la paleta para compartirla o usarla como plantilla CSS.")
        }
    }
}
