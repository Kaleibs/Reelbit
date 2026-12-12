# Reelbit

**English** · [Español](LEEME.md)

Save the last few seconds of your game with a button or shortcut. Trim the clip, adjust the audio and export a copy to share. Reelbit runs on Linux and keeps your files on your computer.

While recording is active, GPU Screen Recorder keeps a rolling replay in RAM. Once the buffer fills up, new footage replaces the oldest footage. If you choose a one-minute replay and save after 20 seconds, you get those 20 seconds. You can close the gallery and keep recording.

[Installation](#installation) · [First clip](#first-clip) · [Audio](#audio) · [Editor](#editor) · [Themes and language](#themes-and-language) · [Troubleshooting](#troubleshooting)

## Installation

Reelbit detects **Wayland and X11** sessions on Linux. You can browse and edit without starting capture. Recording requires a systemd user session, PipeWire and hardware H.264 encoding supported by GPU Screen Recorder.

| Session | Recording and screenshots |
| --- | --- |
| Wayland, e.g. GNOME, KDE Plasma or COSMIC | Install `xdg-desktop-portal` and your desktop’s backend. The picker uses ScreenCast. Images require the [Screenshot portal](https://flatpak.github.io/xdg-desktop-portal/docs/doc-org.freedesktop.portal.Screenshot.html). Your desktop may ask permission each time. |
| Hyprland and Sway | Recording also uses the portal. For screenshots, Reelbit tries `grim` on the focused display first, then the portal. |
| X11, e.g. Xfce, MATE, Cinnamon, LXQt or Plasma | Record the first display or choose an output listed by `xrandr`. Screenshots include **the entire X11 desktop** using FFmpeg with `x11grab`. |

These desktops are examples of each session type. Feature availability depends on your desktop services and graphics driver.

### Dependencies

Package names below are for Arch and CachyOS. On other distributions, include the Qt 6 and D-Bus development packages.

| Purpose | Packages and tools |
| --- | --- |
| Build | Rust with 2024 edition support, Cargo, a C++ compiler, `dbus`, `pkgconf` and `qmake6` |
| Interface and video | `qt6-base`, `qt6-declarative`, `qt6-svg`, `qt6-multimedia`, `qt6-multimedia-ffmpeg`, `ffmpeg` and `ttf-fira-sans` |
| Recording and audio | `gpu-screen-recorder` with `-ipc` (reference version 6.2.1), `pipewire`, `pipewire-audio`, `pipewire-pulse`, `wireplumber` and `libpulse` |
| Desktop | `xdg-user-dirs`, `glib2`, `libnotify` and `sound-theme-freedesktop` |
| Clipboard and monitors | `wl-clipboard` on Wayland. On X11, `xclip`, `xorg-xrandr` and `xorg-xprop` |
| Installer | `bash`, `coreutils`, `sed` and a systemd user session. Optional Arch download requires `pacman`, `curl` and `libarchive` |

Use Qt 6.6 or later. The optional `noise-suppression-for-voice` package adds microphone noise reduction.

### Build and launch

Extract the project and open a terminal in the directory containing [Cargo.toml](Cargo.toml). Run the installer as your regular user, without `sudo`.

```bash
bash ./install.sh
~/.local/bin/reelbit
```

The [installer](install.sh) reuses the local recorder or looks for a native executable on PATH. If missing on Arch, it downloads the package using pacman metadata and checks its SHA-256. On other distributions install the native executable first. To set the path to Qt, use `QMAKE=/path/to/qmake6 bash ./install.sh`. Installation adds a launcher and systemd user units without starting recording.

**Switch to English on first launch** by opening **Ajustes → Idioma**, choosing **English** and clicking **Save**. The interface starts in Spanish.

### Desktop shortcuts

In **Settings → Shortcuts**, copy the two commands into your desktop’s keyboard settings. For example, assign **F8** to `~/.local/bin/reelbit --save` and **F9** to `~/.local/bin/reelbit --shot`. The copy buttons use absolute paths. Both commands work with the gallery closed and appear as actions in supported launchers.

### Enable F8 and F9 in Hyprland

1. Open Reelbit once to generate `~/.config/reelbit/hyprland.lua`.
2. Add the contents of [reelbit.lua](reelbit.lua) **once** to a Lua file that Hyprland loads. On ML4W this may be `~/.config/hypr/custom.lua`. The snippet loads the shortcuts and centers the floating window.
3. If an older configuration binds F8 directly to `reelbit --save`, remove that old binding to avoid duplicate clips. Run `hyprctl reload`.

In **Settings → Shortcuts**, choose a key, a modifier combination or a side mouse button. Press **Esc** to cancel. Reelbit regenerates its shortcut file and reloads Hyprland when bindings change. Make lasting changes through the app.

## First clip

1. Launch **Reelbit** and press **Ctrl+,** to open **Settings → Recording**. The defaults are 30 seconds, 1080p and 60 FPS.
2. Check **Audio**. A fresh installation records the default computer output with the microphone off.
3. On Wayland click **Start recording** and choose a screen when prompted. On X11 select a display under **Settings → Recording → Monitor** before starting.
4. Wait for **Recording**. After a play, click **Save clip** or use your shortcut. Open **Clips** to watch the replay.
5. Click **Screenshot** or use your shortcut to save a PNG under **Screenshots**. Reelbit tries to copy the image to the clipboard. This works even when recording is off.

The folder button opens the library. By default, clips live in the `Reelbit` subdirectory of your XDG videos directory. Run `xdg-user-dir VIDEOS` to find the parent directory.

> [!IMPORTANT]
> Recording can include other visible windows and sounds from your selected outputs. Click **Stop** to end recording. Save any replay you want to keep first. Stopping or restarting the recorder clears the buffer.

## Quality and storage

![Recording settings showing 30 seconds at 1080p and 60 FPS with an estimated size of 45 MB](docs/images/capture-en.png)

Choose a replay length of **15, 30, 60, 120 or 300 seconds**. The resolution is an upper bound. Smaller displays keep their native dimensions.

| Maximum resolution | Auto at 30 FPS | Auto at 60 FPS | One minute of video at 60 FPS |
| --- | ---: | ---: | ---: |
| 720p | 3 Mbps | 6 Mbps | ≈ 45 MB |
| 1080p | 6 Mbps | 12 Mbps | ≈ 90 MB |
| 1440p | 11 Mbps | 22 Mbps | ≈ 165 MB |

Move the **Video bitrate** slider to set a fixed target between **1 and 100 Mbps**. Manual values stay fixed when you change frame rate or resolution. To estimate video size in MB, multiply Mbps by seconds and divide by eight. Audio, container overhead and encoder behavior affect the final file size.

Click the drive icon to open **Settings → Library**. The panel shows available space on the drive that holds your clips, along with separate totals for the library and cache. The reading refreshes when the library changes and every 15 seconds while the window is active. Available space excludes system reserves.

> [!WARNING]
> The default storage limit is **Unlimited**. If you choose 25, 50, 100, 200 or 500 GB, saving a clip or screenshot can **permanently delete** older files without moving them to the trash. Favorites and the file you just saved are protected, even if they exceed the limit together. The cache is excluded. Reelbit skips cleanup if it cannot read the favorites index.

## Audio

In **Settings → Audio**, set **Computer audio** and **Microphones** independently.

| What to record | Computer audio | Microphones |
| --- | --- | --- |
| Sound from the usual output | Default | None |
| All outputs and your voice | All | Default |
| Your voice alone | None | Choose → select your microphone |
| A specific output and an audio interface | Choose → select the output | Choose → select the input |
| Silent video | None | None |

**All** includes outputs you connect during a game. To edit game audio and voice chat separately, route each application to a different output, select both under **Choose** and enable **Separate tracks**. Applications that already share one output will be recorded together.

- The dials adjust recorded levels from 0 to 150%. Double-click to reset to 100%. Your listening volume stays the same.
- **Reduce noise** applies RNNoise to the selected microphone. If it cuts off the start of sentences, try a lower setting.
- **Refresh devices** updates the list. If the default output changes while a mix is active, you may need to restart recording.
- If the button says **Apply and restart**, save your replay first. This can happen when changing sources, enabling noise reduction or adjusting the volume of a directly recorded source for the first time.

## Gallery

Drag a video or image into the window or press **Ctrl+O** to import a copy. Hover over a thumbnail for a muted preview. Press **Ctrl+F** to search by time, game or file name.

When you use a shortcut, Reelbit checks the active window on Hyprland, Sway and X11 to identify Steam games, gamescope and full-screen windows. Cover art comes from Steam’s local cache. Other Wayland desktops save clips without an automatic game tag.

Use **Ctrl+click** to select multiple files. **Ctrl+A** selects visible items, **Esc** clears the selection and **Delete** asks for confirmation before moving files to the desktop trash. Right-click to rename, copy or favorite a file. You can turn off save sounds and notifications in **Settings → Library**.

## Editor

Open a clip, move the playhead to the start of the play and press **I**. Find the end and press **O**. You can also drag the ends of the selection. **Save trim** creates an H.264 MP4 copy and leaves the original intact.

| Key | Action |
| --- | --- |
| **Space** | Play or pause |
| **←** / **→** | Step backward or forward by 0.1 seconds |
| **I** / **O** | Set the start or end point |
| **Ctrl+S** | Save the trim |
| **Ctrl+Shift+S** | Open Share |
| **F2** | Rename the clip |
| **Esc** | Close Share or return to the gallery |

For multi-track clips, click a track’s speaker to preview it and adjust its level between 0 and 200%. **Save trim** and **Original** exports without a size limit preserve separate tracks. Portrait and size-limited MP4 exports mix the tracks into one.

In **Share**, choose **Original**, **Portrait 9:16** or **GIF**. Drag the portrait frame to keep the action in view. GIFs are silent, run at 15 FPS and can last up to 20 seconds. For MP4 files, you can set a 10, 50 or 500 MB limit. If the clip is too large, shorten the selection or raise the limit.

**Copy when done** puts the file on the clipboard so you can paste it into another app. Reelbit does not upload your clips.

## Themes and language

![Theme editor showing the Ocean preset, color swatches and CSS import and export buttons](docs/images/themes-en.png)

**Settings → Language** offers Español, English, Français and Deutsch. Native dialogs may follow your system language. You can switch themes and languages without restarting recording.

Under **Settings → Themes**, choose Original, Light, Ocean or Plum. Click a color or adjust the corner radius to create a **Custom** copy. **Save** keeps your changes. **Discard** or **Esc** restores the previous appearance. If a palette makes the controls hard to read, press **Ctrl+Shift+R** inside Settings to restore Original.

**Export CSS** saves the palette to a new file. Export your custom design before replacing it. With **Import CSS**, you can open [Bosque.css](themes/Bosque.css) or override just a few variables in the current theme.

```css
:root {
  --marker: #78d5bf;
  --radius: 6px;
}
```

Reelbit accepts local CSS files up to 64 KiB with a single `:root` block, comments and `#RRGGBB` colors. It reads only the variables listed below. Import the file again after editing it.

| Variables | Elements |
| --- | --- |
| `--bg`, `--raised`, `--sunk` | Background, panels and fields |
| `--hover`, `--lift`, `--line` | Hover, selection and borders |
| `--text`, `--muted`, `--faint` | Primary, secondary and dimmed text |
| `--paper`, `--ink` | Primary button background and text |
| `--marker`, `--tally` | Accent and recording indicator |
| `--radius` | Corner radius from `0px` to `16px` |

## Background recording and status bar

Enable **Settings → Recording → Start at login**. The gallery stays closed. You may see a screen picker on first use.

- On Hyprland, [reelbit.timer](reelbit.timer) starts [reelbit.service](reelbit.service) about eight seconds after `hyprland-session.target` becomes active.
- Other desktops share a separate option that creates `~/.config/autostart/reelbit-capture.desktop` (or the equivalent under `XDG_CONFIG_HOME`). On compositors without [XDG autostart](https://specifications.freedesktop.org/autostart/latest/), add `~/.local/bin/reelbit --autostart` to your startup commands after enabling the option.

To disable autostart, turn the option off in the same desktop. Save pending clips first. You can also stop the Hyprland timer and the current service from the terminal.

```bash
systemctl --user disable --now reelbit.timer
systemctl --user stop reelbit.service
```

**Optional Minimal Bar integration.** [bar.py](integration/bar.py) targets a specific Quickshell configuration. If it matches yours, back up `shell.qml` before running `python3 integration/bar.py /path/to/shell.qml`. The icon opens or focuses Reelbit. Red means video is active, yellow means the recorder is waiting for a signal and gray means recording is off.

## Troubleshooting

| Problem | What to check |
| --- | --- |
| Shortcut does nothing | Confirm that the status says **Recording**. Try `~/.local/bin/reelbit --save`. If that works, check desktop shortcuts or [reelbit.lua](reelbit.lua) on Hyprland. |
| Wrong monitor | Stop recording and open **Settings → Recording → Monitor**. Click **Change** on Wayland or select the output on X11. Start recording again. |
| Voice missing | Check the input under **Audio**. For separate tracks, preview each one in the editor. Some players only play the first track. |
| Recording will not start | Check PipeWire, your graphics driver and the Wayland portal or X11 `xrandr` output. Inspect the logs using the commands below. |
| Recording broke after an FFmpeg update | Update the native recorder. For a local Arch copy run `REELBIT_REFRESH_GSR=1 bash ./install.sh`. |

```bash
systemctl --user status reelbit.service reelbit.timer
journalctl --user -u reelbit.service -b -n 80 --no-pager
```

### Local files

| Path | Contents |
| --- | --- |
| `~/.config/reelbit/capture.json` | Recording, audio, shortcuts, storage limit, language and theme |
| `~/.config/reelbit/library.json` | Favorites, games and track names |
| `~/.config/reelbit/hyprland.lua` | Generated shortcuts |
| `~/.config/reelbit/screen*.token` | Per-desktop portal permissions. Keep these private. |
| `~/.cache/reelbit/` | Thumbnails, metadata and timeline previews |
| `~/.local/share/reelbit/` | Installed interface, recorder and licenses |

## Development

The core is written in Rust. Qt Quick draws the interface, Qt Multimedia plays clips and FFmpeg generates previews and exports. The exporter tries NVENC and can fall back to libx264.

- [main.rs](src/main.rs) coordinates the window, service and replay requests. [keys.rs](src/keys.rs) generates the shortcuts.
- [desktop.rs](src/desktop.rs) detects the session and [portal.rs](src/portal.rs) requests screenshots from the desktop.
- [audio.rs](src/audio.rs) builds PipeWire mixes. [library.rs](src/library.rs) manages the library and [media.rs](src/media.rs) processes files.
- [Main.qml](ui/Main.qml) contains the gallery and [Editor.qml](ui/Editor.qml) handles trimming. [SettingsSheet.qml](ui/SettingsSheet.qml) manages settings previews.
- [Theme.qml](ui/Theme.qml), [ThemePanel.qml](ui/ThemePanel.qml) and [appearance.rs](src/appearance.rs) define themes and the CSS format.
- In [translations.json](src/translations.json), each Spanish key has English, French and German translations in that order. Keep the `%1` and `%2` placeholders. The table is compiled into the binary and shared with [I18n.qml](ui/I18n.qml).

Run the tests and open the local interface from the project root.

```bash
QMAKE=qmake6 cargo test --release --locked
QT_QPA_PLATFORM=offscreen QT_QUICK_BACKEND=software /usr/lib/qt6/bin/qmltestrunner -input tests
QMAKE=qmake6 cargo run --release --locked -- --dev
```

`--dev` loads QML from the project and still uses your preferences. To use a different library, set `REELBIT_LIBRARY` for the relevant process. Live capture requires a graphical session and, on Wayland, portal permission. The live mixing test needs isolated test devices and is skipped by default.
