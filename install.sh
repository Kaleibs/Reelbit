#!/usr/bin/env bash
# Instalación de usuario. No activa la captura ni cambia los atajos del escritorio.
set -euo pipefail
cd "$(dirname "$0")"
app="$HOME/.local/share/reelbit"
export QMAKE="${QMAKE:-qmake6}"
cargo build --locked --release

# Un grabador nativo evita depender de pacman en otras distribuciones.
recorder="$app/gpu-screen-recorder"
if [[ ! -x "$recorder" || ${REELBIT_REFRESH_GSR:-0} == 1 ]]; then
    if [[ ! -e "$recorder" ]] && command -v gpu-screen-recorder >/dev/null; then
        recorder=$(command -v gpu-screen-recorder)
    elif command -v pacman >/dev/null; then
        read -r url hash < <(pacman -Sp --print-format '%l %h' gpu-screen-recorder | tail -1)
        [[ "$hash" =~ ^[[:xdigit:]]{64}$ ]]
        if ! echo "$hash  target/gsr.pkg" | sha256sum -c --status 2>/dev/null; then
            curl -fsSL --max-time 60 "$url" -o target/gsr.pkg
        fi
        echo "$hash  target/gsr.pkg" | sha256sum -c
        mkdir -p target/gsr
        bsdtar -xf target/gsr.pkg -C target/gsr usr/bin/gpu-screen-recorder usr/share/licenses
        install -CDm755 target/gsr/usr/bin/gpu-screen-recorder "$recorder"
        install -Dm644 -t "$app/licenses" target/gsr/usr/share/licenses/*/*
    else
        echo 'Instala gpu-screen-recorder con soporte para -ipc y vuelve a ejecutar el instalador.' >&2
        exit 1
    fi
fi
options=$("$recorder" --help 2>&1 || true)
for flag in -ipc -replay-storage -portal-session-token-filepath -fallback-cpu-encoding; do
    if [[ "$options" != *"$flag "* ]]; then
        echo "Revisa o actualiza $recorder. Falta la opción $flag." >&2
        exit 1
    fi
done

install -Dm755 target/release/reelbit "$HOME/.local/bin/reelbit"
install -Dm644 -t "$app/ui" ui/*.qml ui/*.svg ui/qmldir
install -Dm644 ui/reelbit.svg "$HOME/.local/share/icons/hicolor/scalable/apps/reelbit.svg"
install -Dm644 -t "$HOME/.config/systemd/user" reelbit.service reelbit.timer
desktop="$HOME/.local/share/applications/reelbit.desktop"
install -Dm644 reelbit.desktop "$desktop"
launcher=$(printf '%s' "$HOME/.local/bin/reelbit" | sed 's/%/%%/g; s/[&|\\]/\\&/g')
sed -i "s|^Exec=reelbit|Exec=\"$launcher\"|" "$desktop"
if command -v desktop-file-validate >/dev/null; then
    desktop-file-validate "$desktop"
fi
systemctl --user daemon-reload
if command -v update-desktop-database >/dev/null; then
    update-desktop-database "$HOME/.local/share/applications"
fi
