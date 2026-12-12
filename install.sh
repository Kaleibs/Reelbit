#!/usr/bin/env bash
# Instalación de usuario para CachyOS con Qt 6. No activa la captura.
set -euo pipefail
cd "$(dirname "$0")"
QMAKE=qmake6 cargo build --locked --release
read -r url hash < <(pacman -Sp --print-format '%l %h' gpu-screen-recorder |tail -1)
if ! echo "$hash  target/gsr.pkg" | sha256sum -c --status 2>/dev/null; then
    curl -fsSL --max-time 60 "$url" -o target/gsr.pkg
fi
echo "$hash  target/gsr.pkg" | sha256sum -c
mkdir -p target/gsr
bsdtar -xf target/gsr.pkg -C target/gsr usr/bin/gpu-screen-recorder usr/share/licenses
app="$HOME/.local/share/reelbit"
install -Dm755 target/release/reelbit "$HOME/.local/bin/reelbit"
install -CDm755 target/gsr/usr/bin/gpu-screen-recorder "$app/gpu-screen-recorder"
rm -f "$app/ui/tape.svg"
install -Dm644 -t "$app/ui" ui/*.qml ui/*.svg ui/qmldir
install -Dm644 -t "$app/licenses" target/gsr/usr/share/licenses/*/*
install -Dm644 ui/reelbit.svg "$HOME/.local/share/icons/hicolor/scalable/apps/reelbit.svg"
install -Dm644 reelbit.service "$HOME/.config/systemd/user/reelbit.service"
install -Dm644 reelbit.timer "$HOME/.config/systemd/user/reelbit.timer"
desktop="$HOME/.local/share/applications/reelbit.desktop"
install -Dm644 reelbit.desktop "$desktop"
sed -i "s|^Exec=reelbit$|Exec=\"$HOME/.local/bin/reelbit\"|" "$desktop"
desktop-file-validate "$desktop"
systemctl --user daemon-reload
update-desktop-database "$HOME/.local/share/applications"
