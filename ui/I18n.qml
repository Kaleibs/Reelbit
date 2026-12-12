pragma Singleton
import QtQuick

QtObject {
    property string language: "es"
    property var messages: ({})
    readonly property int column: ["en", "fr", "de"].indexOf(language)
    readonly property var locale: Qt.locale(({es:"es_ES", en:"en_US", fr:"fr_FR", de:"de_DE"})[language])
    readonly property string decimal: language === "en" ? "." : ","

    // Los argumentos se sustituyen al final. Un nombre de archivo que incluya
    // un porcentaje nunca se interpreta como una segunda plantilla.
    function t(source, ...args) {
        const row = messages[source];
        const text = column >= 0 && Array.isArray(row) ? row[column] : source;
        return args.length ? text.replace(/%([1-9])/g, (_, i) => String(args[Number(i) - 1])) : text;
    }
    function key(label) {
        return label.split(" + ").map(part => part.startsWith("Tecla ") ? t("Tecla %1", part.slice(6)) : t(part)).join(" + ");
    }
    function error(message) {
        const match = message.match(/^No cabe en (\d+) MB\./);
        return match ? t("No cabe en %1 MB. Acorta el recorte o elige un tamaño mayor.", match[1]) : t(message);
    }
}
