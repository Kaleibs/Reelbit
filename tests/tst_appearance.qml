pragma ComponentBehavior: Bound
import QtQuick
import QtTest
import "../ui"

Item {
    id: root
    width: 590
    height: 455
    property var prefs: ({})
    ThemePanel {
        id: themes
        anchors.fill: parent
        appearance: root.prefs
        onChange: patch => {
            root.prefs = Object.assign({}, root.prefs, patch);
            Theme.appearance = root.prefs;
        }
    }
    LanguagePanel {
        id: languages
        anchors.fill: parent
        visible: false
        current: I18n.language
        onPicked: code => I18n.language = code
    }
    TestCase {
        name: "Appearance"
        when: windowShown
        function init() {
            root.prefs = {theme: "classic", custom: null};
            Theme.appearance = root.prefs;
        }
        function cleanup() {
            Theme.appearance = {theme: "classic", custom: null};
            I18n.language = "es";
            I18n.messages = {};
            themes.visible = true;
            languages.visible = false;
        }
        function test_custom_theme() {
            mouseClick(findChild(themes, "theme-day"));
            compare(Theme.colors.bg, "#f4f3ef");
            const chip = findChild(themes, "color-bg");
            verify(chip.width > 145);
            const slider = findChild(themes, "corner-radius");
            mouseClick(slider, 4, slider.height / 2);
            compare(root.prefs.theme, "custom");
            compare(Theme.radius, 0);
            themes.customize({marker: "#ffaa88"});
            compare(Theme.colors.marker, "#ffaa88");
            mouseClick(findChild(themes, "theme-classic"));
            compare(Theme.colors.marker, "#e8c25a");
            mouseClick(findChild(themes, "theme-custom"));
            compare(Theme.colors.marker, "#ffaa88");
            compare(Theme.radius, 0);
            themes.finished("importTheme", null, "CSS inválido");
            compare(Theme.colors.marker, "#ffaa88");
        }
        function test_languages() {
            themes.visible = false;
            languages.visible = true;
            I18n.messages = {"Guardar": ["Save", "Enregistrer", "Speichern"]};
            for (const [code, expected] of [["en","Save"],["fr","Enregistrer"],["de","Speichern"],["es","Guardar"]]) {
                mouseClick(findChild(languages, "language-" + code));
                compare(I18n.t("Guardar"), expected);
                compare(I18n.t("%1 / %2", "%2", "B"), "%2 / B");
                compare(I18n.t("Sin traducir"), "Sin traducir");
            }
        }
    }
}
