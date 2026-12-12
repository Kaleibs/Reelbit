//! Separamos el tipo de sesión del escritorio. Tener DISPLAY en Wayland es
//! habitual por XWayland y no significa que se deba grabar la raíz de X11.
use super::*;

#[derive(Clone, Copy, PartialEq, Debug)]
pub enum Session {
    Hyprland,
    Sway,
    Wayland,
    X11,
}

fn classify(
    kind: &str,
    desktops: &str,
    wayland: bool,
    display: bool,
    hypr: bool,
    sway: bool,
) -> Session {
    if kind == "x11" || (kind != "wayland" && !wayland && display) {
        return Session::X11;
    }
    let has = |name| desktops.split(':').any(|s| s.eq_ignore_ascii_case(name));
    if has("Hyprland") || (desktops.is_empty() && hypr) {
        Session::Hyprland
    } else if has("sway") || (desktops.is_empty() && sway) {
        Session::Sway
    } else {
        Session::Wayland
    }
}

pub fn current() -> Session {
    let present = |name: &str| env::var_os(name).is_some_and(|s| !s.is_empty());
    classify(
        &env::var("XDG_SESSION_TYPE").unwrap_or_default(),
        &env::var("XDG_CURRENT_DESKTOP")
            .or_else(|_| env::var("XDG_SESSION_DESKTOP"))
            .unwrap_or_default(),
        present("WAYLAND_DISPLAY"),
        present("DISPLAY"),
        present("HYPRLAND_INSTANCE_SIGNATURE"),
        present("SWAYSOCK"),
    )
}

pub fn token(session: Session) -> PathBuf {
    // Conservamos el permiso de Hyprland al probar otro escritorio.
    let name = match session {
        Session::Hyprland => "screen.token".into(),
        _ => {
            let desktop = env::var("XDG_CURRENT_DESKTOP")
                .unwrap_or_default()
                .chars()
                .filter(|c| c.is_ascii_alphanumeric())
                .take(64)
                .collect::<String>()
                .to_ascii_lowercase();
            format!(
                "screen-{}.token",
                if desktop.is_empty() {
                    "wayland"
                } else {
                    &desktop
                }
            )
        }
    };
    config().with_file_name(name)
}

pub fn recorder_path() -> PathBuf {
    let local = install().join("gpu-screen-recorder");
    if local.is_file() {
        local
    } else {
        PathBuf::from("gpu-screen-recorder")
    }
}

fn output(cmd: &str, args: &[&str]) -> Option<String> {
    let out = Command::new(cmd).args(args).output().ok()?;
    out.status
        .success()
        .then(|| String::from_utf8_lossy(&out.stdout).into_owned())
}

// En X11 solo ofrecemos salidas conectadas y con una geometría activa.
fn outputs(query: &str) -> Vec<String> {
    query
        .lines()
        .filter_map(|line| {
            let mut words = line.split_whitespace();
            let name = words.next()?;
            if words.next()? != "connected" || !words.any(|s| s.contains('x') && s.contains('+')) {
                return None;
            }
            Some(name.to_string())
        })
        .collect()
}
pub fn monitors() -> Vec<String> {
    outputs(&output("xrandr", &["--query"]).unwrap_or_default())
}

// Validar el monitor solo si se va a iniciar la captura. Desconectar una
// pantalla no debería impedir guardar otros cambios, como el idioma.
pub fn check_monitor(opts: &Value) -> Result<()> {
    let name = opts["x11Monitor"].as_str().unwrap_or("");
    if current() == Session::X11 && !name.is_empty() && !monitors().iter().any(|m| m == name) {
        return Err("El monitor ya no está disponible. Elige otro en Ajustes.".into());
    }
    Ok(())
}

pub fn capture_args(cmd: &mut Command, session: Session, opts: &Value) {
    cmd.arg("-w");
    if session == Session::X11 {
        let monitor = opts["x11Monitor"].as_str().unwrap_or("");
        cmd.env_remove("WAYLAND_DISPLAY");
        cmd.arg(if monitor.is_empty() {
            "screen"
        } else {
            monitor
        });
    } else {
        cmd.args([
            "portal",
            "-restore-portal-session",
            "yes",
            "-portal-session-token-filepath",
        ])
        .arg(token(session));
    }
}

pub fn clipboard(mime: &str) -> Command {
    if current() == Session::X11 {
        let mut cmd = Command::new("xclip");
        cmd.args(["-selection", "clipboard", "-t", mime, "-i"]);
        cmd
    } else {
        let mut cmd = Command::new("wl-copy");
        cmd.args(["--type", mime]);
        cmd
    }
}
pub fn clipboard_error() -> String {
    if current() == Session::X11 {
        "Instala xclip para usar el portapapeles en X11."
    } else {
        "Instala wl-clipboard para copiar archivos."
    }
    .into()
}

fn sway_focus(tree: &Value) -> Option<&Value> {
    if tree["focused"] == true {
        return Some(tree);
    }
    ["nodes", "floating_nodes"]
        .iter()
        .filter_map(|k| tree[*k].as_array())
        .flatten()
        .find_map(sway_focus)
}
pub fn window() -> Option<Value> {
    match current() {
        Session::Hyprland => {
            serde_json::from_str(&output("hyprctl", &["activewindow", "-j"])?).ok()
        }
        Session::Sway => {
            let tree: Value =
                serde_json::from_str(&output("swaymsg", &["-t", "get_tree", "-r"])?).ok()?;
            let w = sway_focus(&tree)?;
            Some(
                json!({"class":w["app_id"].as_str().or(w["window_properties"]["class"].as_str()),
                "title":w["name"],"fullscreen":w["fullscreen_mode"]}),
            )
        }
        Session::X11 => {
            let root = output("xprop", &["-root", "_NET_ACTIVE_WINDOW"])?;
            let id = root.split_whitespace().last()?;
            if u64::from_str_radix(id.strip_prefix("0x")?, 16).ok()? == 0 {
                return None;
            }
            let props = output(
                "xprop",
                &["-id", id, "WM_CLASS", "_NET_WM_NAME", "_NET_WM_STATE"],
            )?;
            let get = |key: &str| {
                props
                    .lines()
                    .find(|line| line.starts_with(key))?
                    .split_once(" = ")
                    .map(|p| p.1)
            };
            let class = get("WM_CLASS")?.rsplit(", ").next()?.trim_matches('"');
            let name = get("_NET_WM_NAME").map(|s| s.trim_matches('"'));
            Some(
                json!({"class":class,"title":name,"fullscreen":get("_NET_WM_STATE").unwrap_or("").contains("_NET_WM_STATE_FULLSCREEN")}),
            )
        }
        // El portal de grabación no revela qué ventana tiene el foco.
        Session::Wayland => None,
    }
}

fn focused_output() -> Option<String> {
    let raw = match current() {
        Session::Hyprland => output("hyprctl", &["monitors", "-j"])?,
        Session::Sway => output("swaymsg", &["-t", "get_outputs", "-r"])?,
        _ => return None,
    };
    let list: Value = serde_json::from_str(&raw).ok()?;
    list.as_array()?.iter().find(|m| m["focused"] == true)?["name"]
        .as_str()
        .map(str::to_string)
}

pub fn screenshot(part: &Path) -> Result<()> {
    let failed = "No se pudo capturar la pantalla.";
    let mut cmd = match current() {
        Session::X11 => {
            let mut cmd = Command::new("ffmpeg");
            cmd.args(["-v", "error", "-nostdin", "-f", "x11grab", "-i"])
                .arg(env::var_os("DISPLAY").ok_or(failed)?)
                .args([
                    "-frames:v",
                    "1",
                    "-c:v",
                    "png",
                    "-threads",
                    "1",
                    "-f",
                    "image2",
                    "-update",
                    "1",
                    "-n",
                ]);
            cmd
        }
        Session::Hyprland | Session::Sway => {
            let mut cmd = Command::new("grim");
            cmd.args(["-t", "png"]);
            if let Some(name) = focused_output() {
                cmd.args(["-o", &name]);
            }
            cmd
        }
        Session::Wayland => return portal::screenshot(part),
    };
    match cmd.arg(part).status() {
        Ok(s) if s.success() => Ok(()),
        _ if current() != Session::X11 => portal::screenshot(part),
        _ => Err(failed.into()),
    }
}

// El gestor de usuario puede arrancar antes que el escritorio (sobre todo en
// sesiones X11). Le pasamos solo las variables gráficas presentes en la sesión.
pub fn sync_session() -> Result<()> {
    let mut vars: Vec<_> = [
        "DISPLAY",
        "XAUTHORITY",
        "WAYLAND_DISPLAY",
        "XDG_SESSION_TYPE",
        "XDG_CURRENT_DESKTOP",
        "XDG_SESSION_DESKTOP",
        "SWAYSOCK",
        "HYPRLAND_INSTANCE_SIGNATURE",
    ]
    .into_iter()
    .filter(|k| env::var_os(k).is_some_and(|v| !v.is_empty()))
    .collect();
    if !vars.contains(&"WAYLAND_DISPLAY") && !vars.contains(&"DISPLAY") {
        return Err("No se encontró una sesión gráfica.".into());
    }
    let kind = if current() == Session::X11 {
        "x11"
    } else {
        "wayland"
    };
    if !vars.contains(&"XDG_SESSION_TYPE") {
        vars.push("XDG_SESSION_TYPE");
    }
    if Command::new("systemctl")
        .args(["--user", "import-environment"])
        .args(vars)
        .env("XDG_SESSION_TYPE", kind)
        .status()
        .is_ok_and(|s| s.success())
    {
        Ok(())
    } else {
        Err("No se pudo contactar con systemd de usuario.".into())
    }
}

fn login_file() -> PathBuf {
    env::var_os("XDG_CONFIG_HOME")
        .map(PathBuf::from)
        .filter(|p| p.is_absolute())
        .unwrap_or_else(|| home().join(".config"))
        .join("autostart/reelbit-capture.desktop")
}

pub fn xdg_login(action: &str) -> Result<Value> {
    let file = login_file();
    let marker = "X-Reelbit-Autostart=true";
    let old = match fs::read_to_string(&file) {
        Ok(text) if text.lines().any(|l| l == marker) => Some(text),
        Err(e) if e.kind() == std::io::ErrorKind::NotFound => None,
        _ => return Err("No se pudo cambiar el inicio automático.".into()),
    };
    match action {
        "is-enabled" => Ok(json!(
            old.is_some_and(|s| !s.lines().any(|l| l == "Hidden=true"))
        )),
        "enable" => {
            fs::create_dir_all(file.parent().unwrap()).map_err(|e| e.to_string())?;
            let exe = home().join(".local/bin/reelbit");
            let path = exe
                .to_string_lossy()
                .replace('\\', "\\\\\\\\")
                .replace('"', "\\\\\"")
                .replace('$', "\\\\$")
                .replace('`', "\\\\`")
                .replace('%', "%%");
            let text = format!(
                "[Desktop Entry]\nType=Application\nName=Reelbit\nExec=\"{path}\" --autostart\nTerminal=false\n{marker}\n"
            );
            let tmp = file.with_extension(format!("{}.tmp", std::process::id()));
            fs::write(&tmp, text)
                .and_then(|_| fs::rename(tmp, file))
                .map_err(|e| e.to_string())?;
            Ok(json!(true))
        }
        "disable" => {
            if old.is_some() {
                fs::remove_file(file).map_err(|e| e.to_string())?;
            }
            Ok(json!(false))
        }
        _ => Err("Acción desconocida".into()),
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    #[test]
    fn sessions() {
        for de in ["KDE", "ubuntu:GNOME", "COSMIC", "river", "niri"] {
            assert_eq!(
                classify("wayland", de, true, true, true, false),
                Session::Wayland
            );
        }
        for de in ["XFCE", "MATE", "X-Cinnamon", "KDE", "LXQt"] {
            assert_eq!(classify("x11", de, false, true, false, false), Session::X11);
        }
        assert_eq!(classify("", "", true, true, false, false), Session::Wayland);
        assert_eq!(
            classify("wayland", "Hyprland:wlroots", true, true, false, false),
            Session::Hyprland
        );
        assert_eq!(
            classify("wayland", "sway", true, true, false, true),
            Session::Sway
        );
        assert_eq!(classify("", "", false, true, false, false), Session::X11);
    }
    #[test]
    fn capture_backends() {
        for session in [
            Session::X11,
            Session::Wayland,
            Session::Sway,
            Session::Hyprland,
        ] {
            let mut c = Command::new("stub");
            capture_args(&mut c, session, &json!({}));
            let args = c
                .get_args()
                .map(|s| s.to_str().unwrap())
                .collect::<Vec<_>>();
            if session == Session::X11 {
                assert_eq!(args, ["-w", "screen"]);
            } else {
                assert_eq!(&args[..2], ["-w", "portal"]);
                assert!(args.contains(&"-portal-session-token-filepath"));
            }
        }
    }

    #[test]
    fn selected_output_only_applies_to_x11() {
        let options = json!({"x11Monitor":"HDMI-1"});
        let mut x11 = Command::new("stub");
        capture_args(&mut x11, Session::X11, &options);
        assert_eq!(x11.get_args().nth(1).unwrap(), "HDMI-1");
        let mut wayland = Command::new("stub");
        capture_args(&mut wayland, Session::Wayland, &options);
        assert_eq!(wayland.get_args().nth(1).unwrap(), "portal");
        assert_eq!(
            outputs(
                "DP-1 connected primary 1024x768+0+0\nHDMI-1 disconnected\nDP-2 connected (normal)"
            ),
            ["DP-1"]
        );
    }

    #[test]
    fn sway_finds_floating_window() {
        let tree = json!({"nodes":[{"floating_nodes":[{"focused":true,"app_id":"game"}]}]});
        assert_eq!(sway_focus(&tree).unwrap()["app_id"], "game");
    }
}
