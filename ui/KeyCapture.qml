pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls.Basic
import "."

// Si no hay un nombre XKB fiable, mandamos el código de tecla directamente a Hyprland.
// También se admiten los botones laterales del ratón.
AbstractButton {
    id: cap
    property var value: ({
            bind: "F8",
            label: "F8"
        })
    signal picked(var value)
    property bool listening: false
    property string held: ""
    implicitHeight: 36
    implicitWidth: Math.max(176, (listening ? prompt.implicitWidth : caps.implicitWidth) + 28)
    hoverEnabled: true
    focusPolicy: Qt.StrongFocus
    Accessible.name: I18n.t("Cambiar atajo: ") + I18n.key(value.label)
    onClicked: {
        listening = true;
        held = "";
        forceActiveFocus();
    }
    onActiveFocusChanged: if (!activeFocus)
        listening = false
    readonly property var names: ({
            [Qt.Key_Print]: ["Print", "Impr Pant"],
            [Qt.Key_SysReq]: ["Print", "Impr Pant"],
            [Qt.Key_Pause]: ["Pause", "Pausa"],
            [Qt.Key_ScrollLock]: ["Scroll_Lock", "Bloq Despl"],
            [Qt.Key_Insert]: ["Insert", "Insert"],
            [Qt.Key_Delete]: ["Delete", "Supr"],
            [Qt.Key_Home]: ["Home", "Inicio"],
            [Qt.Key_End]: ["End", "Fin"],
            [Qt.Key_PageUp]: ["Prior", "Re Pág"],
            [Qt.Key_PageDown]: ["Next", "Av Pág"],
            [Qt.Key_Left]: ["Left", "←"],
            [Qt.Key_Right]: ["Right", "→"],
            [Qt.Key_Up]: ["Up", "↑"],
            [Qt.Key_Down]: ["Down", "↓"],
            [Qt.Key_Space]: ["space", "Espacio"],
            [Qt.Key_Tab]: ["Tab", "Tab"],
            [Qt.Key_Return]: ["Return", "Intro"],
            [Qt.Key_Enter]: ["Return", "Intro"],
            [Qt.Key_Backspace]: ["BackSpace", "Retroceso"],
            [Qt.Key_Menu]: ["Menu", "Menú"],
            [Qt.Key_CapsLock]: ["Caps_Lock", "Bloq Mayús"],
            [Qt.Key_NumLock]: ["Num_Lock", "Bloq Num"],
            [Qt.Key_Minus]: ["minus", "-"],
            [Qt.Key_Equal]: ["equal", "="],
            [Qt.Key_Plus]: ["plus", "+"],
            [Qt.Key_BracketLeft]: ["bracketleft", "["],
            [Qt.Key_BracketRight]: ["bracketright", "]"],
            [Qt.Key_Semicolon]: ["semicolon", ";"],
            [Qt.Key_Apostrophe]: ["apostrophe", "'"],
            [Qt.Key_QuoteLeft]: ["grave", "`"],
            [Qt.Key_Backslash]: ["backslash", "\\"],
            [Qt.Key_Comma]: ["comma", ","],
            [Qt.Key_Period]: ["period", "."],
            [Qt.Key_Slash]: ["slash", "/"],
            [Qt.Key_Less]: ["less", "<"],
            [Qt.Key_Ntilde]: ["ntilde", "Ñ"],
            [Qt.Key_Ccedilla]: ["ccedilla", "Ç"],
            [Qt.Key_masculine]: ["masculine", "º"],
            [Qt.Key_exclamdown]: ["exclamdown", "¡"],
            [Qt.Key_MediaPlay]: ["XF86AudioPlay", "Reproducir"],
            [Qt.Key_MediaTogglePlayPause]: ["XF86AudioPlay", "Reproducir"],
            [Qt.Key_MediaPause]: ["XF86AudioPause", "Pausa multimedia"],
            [Qt.Key_MediaStop]: ["XF86AudioStop", "Detener"],
            [Qt.Key_MediaNext]: ["XF86AudioNext", "Siguiente"],
            [Qt.Key_MediaPrevious]: ["XF86AudioPrev", "Anterior"],
            [Qt.Key_MediaRecord]: ["XF86AudioRecord", "Grabar"],
            [Qt.Key_VolumeUp]: ["XF86AudioRaiseVolume", "Subir volumen"],
            [Qt.Key_VolumeDown]: ["XF86AudioLowerVolume", "Bajar volumen"],
            [Qt.Key_VolumeMute]: ["XF86AudioMute", "Silenciar"],
            [Qt.Key_MicMute]: ["XF86AudioMicMute", "Silenciar micro"],
            [Qt.Key_Calculator]: ["XF86Calculator", "Calculadora"],
            [Qt.Key_HomePage]: ["XF86HomePage", "Inicio web"],
            [Qt.Key_Search]: ["XF86Search", "Buscar"],
            [Qt.Key_LaunchMail]: ["XF86Mail", "Correo"],
            [Qt.Key_Favorites]: ["XF86Favorites", "Favoritos"],
            [Qt.Key_Tools]: ["XF86Tools", "Herramientas"]
        })
    readonly property var pad: ({
            [Qt.Key_Plus]: ["KP_Add", "Num +"],
            [Qt.Key_Minus]: ["KP_Subtract", "Num -"],
            [Qt.Key_Asterisk]: ["KP_Multiply", "Num *"],
            [Qt.Key_Slash]: ["KP_Divide", "Num /"],
            [Qt.Key_Period]: ["KP_Decimal", "Num ."],
            [Qt.Key_Comma]: ["KP_Decimal", "Num ."],
            [Qt.Key_Enter]: ["KP_Enter", "Num Intro"]
        })
    readonly property var modifierKeys: [Qt.Key_Shift, Qt.Key_Control, Qt.Key_Alt, Qt.Key_AltGr, Qt.Key_Meta, Qt.Key_Super_L, Qt.Key_Super_R, Qt.Key_Hyper_L, Qt.Key_Hyper_R]
    function mods(m) {
        const out = [];
        if (m & Qt.MetaModifier)
            out.push(["SUPER", "Super"]);
        if (m & Qt.ControlModifier)
            out.push(["CTRL", "Ctrl"]);
        if (m & Qt.AltModifier)
            out.push(["ALT", "Alt"]);
        if (m & Qt.ShiftModifier)
            out.push(["SHIFT", "Mayús"]);
        return out;
    }
    function finish(m, key) {
        const all = mods(m).concat([key]);
        listening = false;
        picked({
            bind: all.map(p => p[0]).join(" + "),
            label: all.map(p => p[1]).join(" + ")
        });
    }
    // Con Mayús los símbolos dependen de la distribución del teclado. Solo conservamos el
    // nombre de letras, números y teclas de función.
    function keyName(e) {
        const k = e.key;
        const shift = e.modifiers & Qt.ShiftModifier;
        if (k >= Qt.Key_F1 && k <= Qt.Key_F35)
            return ["F" + (k - Qt.Key_F1 + 1), "F" + (k - Qt.Key_F1 + 1)];
        if (e.modifiers & Qt.KeypadModifier) {
            if (k >= Qt.Key_0 && k <= Qt.Key_9)
                return ["KP_" + (k - Qt.Key_0), "Num " + (k - Qt.Key_0)];
            return pad[k] || null;
        }
        if (k >= Qt.Key_A && k <= Qt.Key_Z)
            return [String.fromCharCode(k), String.fromCharCode(k)];
        if (k >= Qt.Key_0 && k <= Qt.Key_9)
            return [String.fromCharCode(k), String.fromCharCode(k)];
        return shift ? null : names[k] || null;
    }
    Keys.onPressed: e => {
        if (!listening)
            return;
        e.accepted = true;
        if (modifierKeys.includes(e.key)) {
            held = mods(e.modifiers).map(p => p[1]).join(" + ");
            return;
        }
        if (e.key === Qt.Key_Escape && !e.modifiers) {
            listening = false;
            return;
        }
        let key = keyName(e);
        if (!key && e.nativeScanCode > 0) {
            const text = e.text.trim();
            key = ["code:" + e.nativeScanCode, text && text.charCodeAt(0) > 32 ? text.toUpperCase() : "Tecla " + e.nativeScanCode];
        }
        if (key)
            finish(e.modifiers, key);
    }
    Keys.onReleased: e => {
        if (listening && modifierKeys.includes(e.key))
            held = mods(e.modifiers).map(p => p[1]).join(" + ");
    }
    MouseArea {
        anchors.fill: parent
        enabled: cap.listening
        acceptedButtons: Qt.BackButton | Qt.ForwardButton | Qt.ExtraButton3 | Qt.ExtraButton4
        onPressed: e => {
            const n = {
                [Qt.BackButton]: ["mouse:275", "Ratón atrás"],
                [Qt.ForwardButton]: ["mouse:276", "Ratón adelante"],
                [Qt.ExtraButton3]: ["mouse:277", "Botón 6 del ratón"],
                [Qt.ExtraButton4]: ["mouse:278", "Botón 7 del ratón"]
            }[e.button];
            if (n)
                cap.finish(e.modifiers, n);
        }
    }
    background: Rectangle {
        radius: Theme.radius
        color: cap.listening ? Theme.sunk : cap.hovered ? Theme.hover : Theme.raised
        border.width: cap.listening || cap.visualFocus ? 2 : 1
        border.color: cap.listening || cap.visualFocus ? Theme.marker : Theme.line
    }
    contentItem: Item {
        Row {
            id: caps
            anchors.centerIn: parent
            spacing: 5
            visible: !cap.listening
            Repeater {
                model: I18n.key(cap.value.label).split(" + ")
                Keycap {
                    required property string modelData
                    label: modelData
                }
            }
        }
        Labelx {
            id: prompt
            anchors.centerIn: parent
            visible: cap.listening
            text: cap.held ? I18n.key(cap.held) + " + …" : I18n.t("Pulsa una tecla")
            color: Theme.marker
            font.pixelSize: 13
            font.weight: Font.Medium
        }
    }
    HoverHandler {
        cursorShape: Qt.PointingHandCursor
    }
}
