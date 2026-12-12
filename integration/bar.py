"""Añade el botón de Reelbit a Minimal Bar. Si ya existe, solo actualiza el atajo."""
from pathlib import Path
import sys
p=Path(sys.argv[1])
s=p.read_text(encoding="utf-8")

# El aviso de la barra muestra el atajo que se haya elegido en Reelbit.
KEY='''    property string reelbitKey: "F8"
    FileView {
        path: Quickshell.env("HOME") + "/.config/reelbit/capture.json"
        watchChanges: true
        onFileChanged: reload()
        onLoaded: {
            try {
                shell.reelbitKey = JSON.parse(text()).keys.save.label || "F8"
            } catch (e) {
                shell.reelbitKey = "F8"
            }
        }
    }
'''
OLD_TIP='"Clic para abrir  ·  F8 para guardar"'
NEW_TIP='"Clic para abrir  ·  " + shell.reelbitKey + " para guardar"'

def add_key(s):
    if 'import Quickshell.Io' not in s:
        s=s.replace('import Quickshell.Widgets','import Quickshell.Widgets\nimport Quickshell.Io',1)
    i=s.index('    function showReelbit() {')
    return s[:i]+KEY+s[i:]

if 'id: reelbitButton' in s:
    if 'reelbitKey' not in s:
        if s.count(OLD_TIP)!=1 or s.count('    function showReelbit() {')!=1:
            raise SystemExit('El botón de Reelbit ha cambiado. Revisa el tooltip a mano.')
        p.write_text(add_key(s.replace(OLD_TIP,NEW_TIP)),encoding="utf-8")
    sys.exit(0)

anchor='            }\n\n            // ===== Centro: reloj'
if not all(s.count(x)==1 for x in (anchor,'import Quickshell.Widgets','    // ---------- Spotify / MPRIS','            + "date', '                if (d.cpu) {')):
    raise SystemExit('Minimal Bar ha cambiado. Revisa los puntos de inserción.')
s=s.replace('import Quickshell.Widgets','import Quickshell.Widgets\nimport Quickshell.Wayland')
s=s.replace('            + "date',r'''            + "if [ -S \"$XDG_RUNTIME_DIR/reelbit.sock\" ]; then echo reelbit 1; else echo reelbit 0; fi; "
            + "date''')
s=s.replace('                if (d.cpu) {','                shell.reelbitSocket = d.reelbit?.[0] === 1;\n                if (d.cpu) {')
i=s.index('    // ---------- Spotify / MPRIS')
s=s[:i]+'''    // La conexión de vídeo solo se activa tras autorizar el portal.
    property bool reelbitSocket: false
    readonly property var reelbitLinks: Pipewire.links.values.filter(
        l => l.target?.name === "gpu-screen-recorder" && l.source?.name === "xdg-desktop-portal-hyprland")
    PwObjectTracker { objects: shell.reelbitLinks }
    readonly property bool reelbitActive: reelbitSocket && reelbitLinks.some(l => l.state === PwLinkState.Active)
    function showReelbit() {
        const window = ToplevelManager.toplevels.values.find(t => t.appId === "reelbit")
        if (window) window.activate()
        else Quickshell.execDetached([Quickshell.env("HOME") + "/.local/bin/reelbit"])
    }

'''+s[i:]
s=add_key(s)
s=s.replace(anchor,'''                Rectangle {
                    Layout.leftMargin: 9
                    Layout.rightMargin: 6
                    implicitWidth: 1
                    implicitHeight: 14
                    color: shell.dim
                    opacity: 0.32
                }
                Item {
                    id: reelbitButton
                    implicitWidth: 30
                    implicitHeight: 36
                    Image {
                        anchors.centerIn: parent
                        width: 20; height: 20
                        sourceSize.width: 40; sourceSize.height: 40
                        source: "file://" + Quickshell.env("HOME") + "/.local/share/reelbit/ui/reelbit.svg"
                        opacity: reelbitMouse.containsMouse || shell.reelbitActive ? 1 : 0.55
                    }
                    Rectangle {
                        x: 18; y: 5; width: 11; height: 11; radius: 6
                        color: shell.bg
                        Rectangle {
                            anchors.centerIn: parent
                            width: 7; height: 7; radius: 4
                            color: shell.reelbitActive ? "#ff464e" : shell.reelbitSocket ? "#ffd066" : shell.dim
                        }
                    }
                    MouseArea {
                        id: reelbitMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: shell.showReelbit()
                    }
                    PopupWindow {
                        anchor.item: reelbitButton
                        anchor.rect.x: -Math.round((implicitWidth - reelbitButton.width)/2)
                        anchor.rect.y: reelbitButton.height + 5
                        visible: reelbitMouse.containsMouse
                        implicitWidth: reelbitTip.implicitWidth + 26
                        implicitHeight: reelbitTip.implicitHeight + 20
                        color: "transparent"
                        Rectangle {
                            anchors.fill: parent; radius: 10
                            color: shell.bg
                            border.color: Qt.alpha(shell.dim, 0.35)
                            Column {
                                id: reelbitTip
                                anchors.centerIn: parent
                                spacing: 4
                                Label { text: "Reelbit  ·  " + (shell.reelbitActive ? "Grabando" : shell.reelbitSocket ? "Sin señal de vídeo" : "Captura detenida") }
                                Label { color: shell.dim; font.pixelSize: 12; text: shell.reelbitActive ? ''' + NEW_TIP + ''' : "Clic para abrir Reelbit" }
                            }
                        }
                    }
                }
'''+anchor)
p.write_text(s,encoding="utf-8")
