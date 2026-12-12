//! Reelbit comparte ejecutable entre la ventana, los atajos y el servicio de captura.
//! Si solo vas a guardar un clip, no hace falta levantar Qt ni abrir la galería.

use qmetaobject::{QPointer, prelude::*, queued_callback};
use serde_json::{Value, json};
use std::{
    env, fs,
    io::{BufRead, BufReader, Write},
    os::unix::{net::UnixStream, process::CommandExt},
    path::{Path, PathBuf},
    process::Command,
    time::Duration,
};

mod appearance;
mod audio;
mod desktop;
mod keys;
mod library;
mod media;
mod portal;
type Result<T> = std::result::Result<T, String>;
fn home() -> PathBuf {
    env::var_os("HOME").unwrap().into()
}
fn install() -> PathBuf {
    home().join(".local/share/reelbit")
}
fn videos() -> PathBuf {
    static DIR: std::sync::OnceLock<PathBuf> = std::sync::OnceLock::new();
    DIR.get_or_init(|| {
        if cfg!(test) {
            let d = env::temp_dir()
                .join(format!(
                    "reelbit-test-{}-{}",
                    std::process::id(),
                    std::time::SystemTime::now()
                        .duration_since(std::time::UNIX_EPOCH)
                        .unwrap()
                        .as_nanos()
                ))
                .join("library");
            fs::create_dir_all(&d).unwrap();
            return d;
        }
        if let Some(dir) = env::var_os("REELBIT_LIBRARY") {
            return dir.into();
        }
        let v = Command::new("xdg-user-dir")
            .arg("VIDEOS")
            .output()
            .ok()
            .map(|r| PathBuf::from(String::from_utf8_lossy(&r.stdout).trim()))
            .filter(|d| d.is_absolute())
            .unwrap_or(home().join("Videos"));
        v.join("Reelbit")
    })
    .clone()
}
fn socket() -> PathBuf {
    PathBuf::from(env::var_os("XDG_RUNTIME_DIR").unwrap()).join("reelbit.sock")
}
fn config() -> PathBuf {
    home().join(".config/reelbit/capture.json")
}
fn settings() -> Value {
    let mut opts = fs::read(config())
        .ok()
        .and_then(|b| serde_json::from_slice(&b).ok())
        .unwrap_or(json!({"seconds":30,"fps":60,"size":"1920x1080","sound":1}));
    audio::migrate(&mut opts);
    keys::migrate(&mut opts);
    migrate(&mut opts);
    opts
}
/// Límites de la biblioteca en GB. El cero desactiva la limpieza automática.
const LIMITS: [u64; 6] = [0, 25, 50, 100, 200, 500];
// Mbps de referencia a 60 FPS. Cero en capture.json deja que Reelbit elija.
const AUTO_MBPS: [(&str, u64); 3] = [("1280x720", 6), ("1920x1080", 12), ("2560x1440", 22)];
const MAX_MBPS: u64 = 100;
fn migrate(opts: &mut Value) {
    appearance::migrate(opts);
    if !opts["x11Monitor"].is_string() {
        opts["x11Monitor"] = json!("");
    }
    if !opts["mbps"].as_u64().is_some_and(|v| v <= MAX_MBPS) {
        opts["mbps"] = json!(0);
    }
    if !opts["library"]["limit"].is_u64() {
        opts["library"] = json!({"limit":0});
    }
    if !opts["feedback"].is_object() {
        opts["feedback"] = json!({"sound":true,"notify":true});
    }
}
fn check(opts: &Value) -> Result<()> {
    appearance::check(opts)?;
    if !LIMITS.contains(&opts["library"]["limit"].as_u64().unwrap_or(u64::MAX)) {
        return Err("Límite de la biblioteca no válido.".into());
    }
    let f = &opts["feedback"];
    if !f["sound"].is_boolean() || !f["notify"].is_boolean() {
        return Err("Aviso al guardar no válido.".into());
    }
    Ok(())
}
/// Al guardar un clip consultamos los nombres que tenía cada pista al empezar la
/// grabación. Se guardan junto al socket y duran lo mismo que la sesión.
fn tracks_file() -> PathBuf {
    socket().with_file_name("reelbit-tracks.json")
}
/// El grabador espera kbit/s. Solo ajustamos por FPS en modo automático,
/// porque si alguien elige 15 Mbps espera conservarlos al pasar de 60 a 30 FPS.
fn recorder(opts: &Value) -> Result<Command> {
    let sec = opts["seconds"].as_u64().unwrap_or_default();
    let fps = opts["fps"].as_u64().unwrap_or_default();
    let size = opts["size"].as_str().unwrap_or_default();
    let auto = AUTO_MBPS
        .iter()
        .find(|(res, _)| *res == size)
        .map(|&(_, rate)| rate)
        .ok_or("Resolución inválida")?;
    let mbps = opts["mbps"]
        .as_u64()
        .filter(|v| *v <= MAX_MBPS)
        .ok_or("Elige Auto o una tasa de vídeo de 1 a 100 Mbps.")?;
    if ![15, 30, 60, 120, 300].contains(&sec) || ![30, 60].contains(&fps) {
        return Err("Ajustes inválidos".into());
    }
    let kbps = if mbps == 0 {
        auto * 1000 * fps / 60
    } else {
        mbps * 1000
    };
    let mut c = Command::new(desktop::recorder_path());
    desktop::capture_args(&mut c, desktop::current(), opts);
    c.args([
        "-s",
        size,
        "-f",
        &fps.to_string(),
        "-fm",
        "vfr",
        "-encoder",
        "gpu",
        "-fallback-cpu-encoding",
        "no",
        "-k",
        "h264",
        "-tune",
        "performance",
        "-bm",
        "cbr",
        "-q",
        &kbps.to_string(),
        "-r",
        &sec.to_string(),
        "-replay-storage",
        "ram",
        "-c",
        "mp4",
        "-v",
        "no",
        "-ipc",
    ])
    .arg(socket())
    .arg("-o")
    .arg(videos());
    Ok(c)
}
fn save() -> Result<Value> {
    let conn =
        UnixStream::connect(socket()).map_err(|_| "Activa la captura en Reelbit primero.")?;
    request_save(conn)
}
/// F8 pide al proceso que ya está grabando que vuelque su búfer de RAM al disco.
fn request_save(mut conn: UnixStream) -> Result<Value> {
    conn.set_read_timeout(Some(Duration::from_secs(30)))
        .map_err(|e| e.to_string())?;
    writeln!(conn, "{}", json!({"id":1,"name":"save-replay"})).map_err(|e| e.to_string())?;
    let mut line = String::new();
    BufReader::new(conn)
        .read_line(&mut line)
        .map_err(|e| e.to_string())?;
    let answer: Value = serde_json::from_str(&line).map_err(|_| "El grabador no respondió.")?;
    if answer["result"] != "ok" {
        return Err("No se pudo guardar el clip. Comprueba el espacio disponible.".into());
    }
    Ok(answer["data"].clone())
}
fn notify(msg: &str, icon: &str) {
    let _ = Command::new("notify-send")
        .args([
            "-a",
            "Reelbit",
            "-i",
            icon,
            "-t",
            "2400",
            "-h",
            "string:x-canonical-private-synchronous:reelbit",
            "Reelbit",
            msg,
        ])
        .status();
}
/// El sonido se reproduce aparte para que el atajo responda enseguida.
fn chime(opts: &Value, name: &str) {
    if opts["feedback"]["sound"] != true {
        return;
    }
    let file = Path::new("/usr/share/sounds/freedesktop/stereo").join(format!("{name}.oga"));
    if file.is_file() {
        let _ = Command::new("pw-play")
            .args(["--volume", "0.6"])
            .arg(file)
            .stdin(std::process::Stdio::null())
            .spawn();
    }
}
/// Primero anotamos el juego y las pistas. Después aplicamos el límite de espacio.
fn file_away(path: &Path, game: Option<&Value>, video: bool, opts: &Value) {
    let mut info = game.cloned().unwrap_or(json!({}));
    if video {
        if let Some(names) = fs::read(tracks_file())
            .ok()
            .and_then(|b| serde_json::from_slice::<Value>(&b).ok())
            .filter(|n| n.as_array().is_some_and(|a| a.len() > 1))
        {
            info["tracks"] = names;
        }
    }
    if info.as_object().is_some_and(|o| !o.is_empty()) {
        let _ = library::tag(path, &info);
    }
    library::enforce(opts, path);
}
/// Leemos el juego antes de guardar. Un aviso podría cambiar la ventana que tiene el foco.
fn save_clip() -> Result<(Option<PathBuf>, Option<Value>)> {
    let game = library::active_game();
    // Margen para sistemas de archivos que redondean la hora de modificación.
    let since = std::time::SystemTime::now() - Duration::from_millis(500);
    let data = save()?;
    let path = data
        .as_str()
        .filter(|s| !s.is_empty())
        .map(|s| videos().join(s))
        .filter(|p| p.is_file())
        .or_else(|| library::newest(since));
    if let Some(p) = &path {
        file_away(p, game.as_ref(), true, &settings());
    }
    Ok((path, game))
}
/// Reiniciar el grabador vacía el búfer. Aquí apartamos lo que se puede aplicar en
/// caliente. La interfaz usa el mismo criterio para avisar antes de guardar.
fn restart_needed(old: &Value, new: &Value) -> bool {
    let strip = |v: &Value| {
        let mut v = v.clone();
        if let Some(o) = v.as_object_mut() {
            o.remove("appearance");
            o.remove("keys");
            o.remove("library");
            o.remove("feedback");
        }
        if let Some(a) = v.get_mut("audio").and_then(Value::as_object_mut) {
            a.remove("levels");
        }
        v
    };
    if strip(old) != strip(new) {
        return true;
    }
    old["audio"]["levels"] != new["audio"]["levels"]
        && !matches!(
            audio::plan(&old["audio"]),
            Ok(audio::Plan::Mix { .. } | audio::Plan::Split { .. })
        )
}
fn save_shot(opts: &Value) -> Result<(PathBuf, &'static str)> {
    let game = library::active_game();
    let path = media::shot()?;
    chime(opts, "camera-shutter");
    let copied = media::copy_image(&path).is_ok();
    file_away(&path, game.as_ref(), false, opts);
    Ok((
        path,
        if copied {
            "Captura guardada y copiada"
        } else {
            "Captura guardada"
        },
    ))
}

fn service(action: &str) -> Result<Value> {
    if matches!(action, "start" | "try-restart") && desktop::current() != desktop::Session::Hyprland
    {
        desktop::sync_session()?;
    }
    let ok = Command::new("systemctl")
        .args(["--user", "--quiet", action, "reelbit.service"])
        .status()
        .map_err(|e| e.to_string())?;
    if !ok.success() {
        return Err("Error del servicio de captura. Consulta journalctl --user -u reelbit.".into());
    }
    Ok(Value::Null)
}
fn autostart(action: &str) -> Result<Value> {
    if desktop::current() != desktop::Session::Hyprland {
        return desktop::xdg_login(action);
    }
    let ok = Command::new("systemctl")
        .args(["--user", "--quiet", action, "reelbit.timer"])
        .status()
        .map_err(|e| e.to_string())?;
    if action != "is-enabled" && !ok.success() {
        return Err("No se pudo cambiar el inicio automático.".to_owned());
    }
    Ok(json!(ok.success() && action != "disable"))
}
/// Las tareas lentas salen del hilo de Qt. Cada respuesta vuelve etiquetada con
/// la operación para que Main.qml sepa qué parte de la ventana actualizar.
fn task(op: &str, data: Value) -> Result<Value> {
    match op {
        "importTheme" => appearance::theme_file(&data, false),
        "exportTheme" => appearance::theme_file(&data, true),
        "shot" => Ok(json!(save_shot(&settings())?.1)),
        "monitors" => Ok(json!(desktop::monitors())),
        "devices" => audio::devices(),
        "start" | "settings" | "apply" => {
            let before = settings();
            // Cambiar de idioma tiene que funcionar incluso si el micro está desconectado.
            // Solo consultamos PipeWire si vamos a usarlo.
            let restart = restart_needed(&before, &data);
            if op == "start" || data["audio"] != before["audio"] || restart {
                audio::plan(&data["audio"])?;
            }
            if op == "start" || (op == "apply" && restart) {
                desktop::check_monitor(&data)?;
            }
            recorder(&data)?;
            keys::check(&data["keys"])?;
            check(&data)?;
            fs::create_dir_all(config().parent().unwrap()).map_err(|e| e.to_string())?;
            let temp = config().with_extension(format!("{}.new", std::process::id()));
            fs::write(&temp, data.to_string())
                .and_then(|_| fs::rename(temp, config()))
                .map_err(|e| e.to_string())?;
            keys::apply(&data["keys"])?;
            if op == "apply" {
                if !restart {
                    return Ok(json!("live"));
                }
                return service("try-restart");
            }
            if op == "start" {
                service("start")
            } else {
                Ok(Value::Null)
            }
        }
        "stop" => service("stop"),
        "login" => autostart("is-enabled"),
        "autostart" => autostart(if data["enabled"] == true {
            "enable"
        } else {
            "disable"
        }),
        "forget" => {
            if service("is-active").is_ok() {
                return Err("Detén la captura antes de cambiar de pantalla.".into());
            }
            match fs::remove_file(desktop::token(desktop::current())) {
                Ok(()) => Ok(Value::Null),
                Err(e) if e.kind() == std::io::ErrorKind::NotFound => Ok(Value::Null),
                Err(e) => Err(e.to_string()),
            }
        }
        "check" => Ok(json!(service("is-active").is_ok())),
        "save" => {
            let (path, _) = save_clip()?;
            chime(&settings(), "complete");
            Ok(json!(path))
        }
        "scan" => media::scan(),
        "disk" => Ok(media::disk(&videos()).unwrap_or(Value::Null)),
        "cache" => Ok(json!(media::cache_bytes())),
        "trim" | "export" => media::export(&data),
        "favorite" => library::favorite(&data),
        "trash" => library::trash(&data),
        "rename" => library::rename(&data),
        "copyFiles" => media::copy_paths(&data),
        "import" => media::import(&data),
        "frames" => media::frames(&data),
        "copy" => media::copy(&data),
        _ => Err("Acción desconocida".into()),
    }
}
#[derive(QObject, Default)]
struct Backend {
    base: qt_base_class!(trait QObject),
    done: qt_signal!(op:QString,result:QString,error:QString),
    init: qt_method!(
        fn init(&self) -> QString {
            let opts = settings();
            let _ = keys::apply(&opts["keys"]);
            json!({"settings":opts,"messages":&*appearance::MESSAGES,"folder":media::url(&videos()),"path":videos(),
                "hyprland":desktop::current()==desktop::Session::Hyprland,
                "x11":desktop::current()==desktop::Session::X11,
                "executable":home().join(".local/bin/reelbit"),
                "keysFile":keys::file(),"maxMbps":MAX_MBPS,
                "autoMbps":AUTO_MBPS.into_iter().collect::<std::collections::BTreeMap<_,_>>()})
                .to_string()
                .into()
        }
    ),
    remind: qt_method!(
        fn remind(&self) {
            let opts = settings();
            let key = opts["keys"]["save"]["label"]
                .as_str()
                .unwrap_or("F8")
                .split(" + ")
                .map(|s| appearance::translate(&opts, s))
                .collect::<Vec<_>>()
                .join(" + ");
            let msg = if desktop::current() == desktop::Session::Hyprland {
                appearance::translate(&opts, "La captura sigue en segundo plano. Pulsa %1 para guardar un clip o abre Reelbit para detenerla.").replace("%1", &key)
            } else {
                appearance::translate(
                    &opts,
                    "La captura sigue en segundo plano. Abre Reelbit para guardar un clip o detenerla.",
                )
            };
            let _ = Command::new("notify-send")
                .args(["-a", "Reelbit", "-i", "reelbit", "Reelbit", &msg])
                .spawn();
        }
    ),
    stamp: qt_method!(
        fn stamp(&self) -> QString {
            format!(
                "{:?}-{}",
                fs::metadata(videos()).and_then(|m| m.modified()).ok(),
                socket().exists()
            )
            .into()
        }
    ),
    ready: qt_method!(
        fn ready(&self) -> bool {
            socket().exists() && UnixStream::connect(socket()).is_ok()
        }
    ),
    run: qt_method!(
        fn run(&self, key: QString, params: QString) {
            let ptr = QPointer::from(self);
            let done = queued_callback(move |(op, val, err): (String, String, String)| {
                if let Some(o) = ptr.as_pinned() {
                    o.borrow().done(op.into(), val.into(), err.into());
                }
            });
            let op = key.to_string();
            let data = serde_json::from_str(&params.to_string()).unwrap_or_default();
            std::thread::spawn(move || match task(&op, data) {
                Ok(v) => done((op, v.to_string(), String::new())),
                Err(e) => done((op, "null".into(), e)),
            });
        }
    ),
}
fn main() {
    let mode = env::args().nth(1).unwrap_or_default();
    if mode == "--save" {
        let opts = settings();
        match save_clip() {
            Ok((_, game)) => {
                chime(&opts, "complete");
                if opts["feedback"]["notify"] == true {
                    let msg = match game.as_ref().and_then(|g| g["name"].as_str()) {
                        Some(name) => {
                            appearance::translate(&opts, "Clip de %1 guardado").replace("%1", name)
                        }
                        None => appearance::translate(&opts, "Clip guardado"),
                    };
                    notify(&msg, "reelbit");
                }
            }
            Err(e) => notify(&appearance::translate(&opts, &e), "reelbit"),
        }
        return;
    }
    if mode == "--levels" {
        audio::follow_levels();
    }
    if mode == "--shot" {
        let opts = settings();
        match save_shot(&opts) {
            Ok((path, msg)) if opts["feedback"]["notify"] == true => {
                notify(&appearance::translate(&opts, msg), &path.to_string_lossy())
            }
            Ok(_) => (),
            Err(e) => notify(&appearance::translate(&opts, &e), "reelbit"),
        }
        return;
    }
    if mode == "--autostart" {
        if desktop::current() != desktop::Session::Hyprland {
            std::thread::sleep(Duration::from_secs(8));
            if desktop::xdg_login("is-enabled") != Ok(json!(true)) {
                return;
            }
            if let Err(e) = service("start") {
                notify(&appearance::translate(&settings(), &e), "reelbit");
            }
        }
        return;
    }
    fs::create_dir_all(videos()).expect("No se pudo crear la biblioteca");
    if mode == "--record" {
        fs::create_dir_all(config().parent().unwrap())
            .expect("No se pudo crear el directorio de Reelbit");
        let _ = fs::remove_file(socket());
        let opts = settings();
        let _ = fs::write(
            tracks_file(),
            json!(audio::track_names(&opts["audio"])).to_string(),
        );
        if let Err(e) = desktop::check_monitor(&opts) {
            notify(&appearance::translate(&opts, &e), "reelbit");
            std::process::exit(1);
        }
        let mut cmd = recorder(&opts).unwrap();
        // El ayudante termina con el servicio, aunque el grabador se cierre por un error.
        let mut helpers = audio::prepare(&mut cmd, &opts["audio"]).unwrap();
        let err = cmd.exec();
        audio::stop(&mut helpers);
        panic!("No se pudo iniciar GPU Screen Recorder: {err}");
    }
    // A partir de aquí solo queda el modo gráfico.
    let backend = qmetaobject::QObjectBox::new(Backend::default());
    let mut engine = QmlEngine::new();
    extern "C" fn logger(
        _: qmetaobject::QtMsgType,
        _: &qmetaobject::QMessageLogContext,
        msg: &QString,
    ) {
        eprintln!("{}", msg);
    }
    qmetaobject::install_message_handler(Some(logger));
    qmetaobject::qtcore::core_application::QCoreApplication::set_organization_name(
        "Reelbit".into(),
    );
    qmetaobject::qtcore::core_application::QCoreApplication::set_application_name("Reelbit".into());
    engine.set_object_property("backend".into(), backend.pinned());
    let ui = if mode == "--dev" {
        Path::new("ui/Main.qml").canonicalize().unwrap()
    } else {
        install().join("ui/Main.qml")
    };
    engine.load_file(ui.to_string_lossy().to_string().into());
    engine.exec();
}

#[cfg(test)]
mod tests {
    use super::*;
    #[test]
    fn replay_request() {
        let (client, server) = UnixStream::pair().unwrap();
        let reply = std::thread::spawn(move || {
            let mut socket = BufReader::new(server);
            let mut line = String::new();
            socket.read_line(&mut line).unwrap();
            assert_eq!(
                serde_json::from_str::<Value>(&line).unwrap(),
                json!({"id":1,"name":"save-replay"})
            );
            writeln!(
                socket.get_mut(),
                "{}",
                json!({"id":1,"result":"ok","data":"test.mp4"})
            )
            .unwrap();
        });
        assert_eq!(request_save(client).unwrap(), "test.mp4");
        reply.join().unwrap();
    }
    #[test]
    fn volume_and_keys_apply_live() {
        let mut old = json!({"seconds":30,"fps":60,"size":"1920x1080","audio":{"output":"selected",
            "outputs":["game"],"input":"none","inputs":[],"levels":{"game":0.5},"denoise":[],"strength":1}});
        keys::migrate(&mut old);
        let mut new = old.clone();
        new["audio"]["levels"]["game"] = json!(0.8);
        new["keys"]["save"] = json!({"bind":"SUPER + F8","label":"Super F8"});
        assert!(!restart_needed(&old, &new));
        new["fps"] = json!(30);
        assert!(restart_needed(&old, &new));
    }
    #[test]
    fn video_rate() {
        let mut opts = json!({"size":"1920x1080","seconds":60,"fps":60});
        migrate(&mut opts);
        assert_eq!(opts["mbps"], 0);
        let quality = |opts: &Value| {
            let cmd = recorder(opts).unwrap();
            let args = cmd.get_args().collect::<Vec<_>>();
            assert!(args.windows(2).any(|p| p[0] == "-bm" && p[1] == "cbr"));
            args[args.iter().position(|a| *a == "-q").unwrap() + 1]
                .to_str()
                .unwrap()
                .to_owned()
        };
        for (res, base) in AUTO_MBPS {
            opts["size"] = json!(res);
            for fps in [30, 60] {
                opts["fps"] = json!(fps);
                opts["mbps"] = json!(0);
                assert_eq!(quality(&opts), (base * 1000 * fps / 60).to_string());
                for rate in [1, 25, 100] {
                    let before = opts.clone();
                    opts["mbps"] = json!(rate);
                    assert!(restart_needed(&before, &opts));
                    assert_eq!(quality(&opts), (rate * 1000).to_string());
                }
            }
        }
        for bad in [json!(-1), json!(101), json!(1.5), json!("8")] {
            opts["mbps"] = bad;
            assert!(recorder(&opts).is_err());
            migrate(&mut opts);
            assert_eq!(opts["mbps"], 0);
        }
    }
    #[test]
    fn rejects_invalid_capture() {
        assert!(recorder(&json!({"size":"1920x1080","seconds":999,"fps":60,"mbps":0})).is_err());
    }
    #[test]
    fn trim_and_import() {
        let src = videos().parent().unwrap().join("Prueba #1 á.mp4");
        let ok = Command::new("ffmpeg")
            .args([
                "-v",
                "error",
                "-f",
                "lavfi",
                "-i",
                "testsrc2=s=320x180:r=30:d=3",
                "-f",
                "lavfi",
                "-i",
                "sine=d=3",
                "-c:a",
                "aac",
                "-c:v",
                "libx264",
                "-g",
                "30",
                "-n",
            ])
            .arg(&src)
            .status()
            .unwrap();
        assert!(ok.success());
        let original = fs::read(&src).unwrap();
        media::import(&json!(media::url(&src))).unwrap();
        let data = media::scan().unwrap();
        assert_eq!(data["libraryBytes"], original.len() as u64);
        assert!(media::cache_bytes().unwrap() > 0);
        let disk = media::disk(&videos()).unwrap();
        assert!(disk["total"].as_u64().unwrap() > 0);
        assert!(disk["available"].as_u64().unwrap() <= disk["total"].as_u64().unwrap());
        assert!(media::disk(&videos().join("missing")).is_none());
        let clip = &data["clips"][0];
        assert_eq!(clip["ms"], 3000);
        assert!(media::frames(clip).unwrap()["url"].is_string());
        assert_eq!(clip["tracks"], 1);
        assert!(media::export(&json!({"path":clip["path"],"from":2000,"to":1000})).is_err());
        let range = json!({"path":clip["path"],"from":450,"to":2450});
        media::export(&range).unwrap();
        media::export(&range).unwrap();
        let small = json!({"path":clip["path"],"from":0,"to":3000,"limit":10,"format":"vertical","crop":0.2});
        media::export(&small).unwrap();
        let gif = json!({"path":clip["path"],"from":0,"to":1000,"format":"gif"});
        let gif_url = media::export(&gif).unwrap();
        let gif_path = percent_encoding::percent_decode_str(
            gif_url.as_str().unwrap().strip_prefix("file://").unwrap(),
        )
        .decode_utf8()
        .unwrap();
        assert!(gif_path.ends_with(".gif") && Path::new(gif_path.as_ref()).is_file());
        let all = media::scan().unwrap();
        assert_eq!(all["clips"].as_array().unwrap().len(), 5);
        let vertical = all["clips"]
            .as_array()
            .unwrap()
            .iter()
            .find(|c| c["name"].as_str().unwrap().starts_with("Vertical"))
            .unwrap();
        assert!(vertical["size"].as_u64().unwrap() <= 10_000_000);
        assert_eq!(vertical["res"], 180);
        let mut trims = 0;
        for c in all["clips"].as_array().unwrap() {
            let name = c["name"].as_str().unwrap();
            if name.starts_with("Recorte · ") {
                trims += 1;
                assert_eq!(c["trimmed"], true);
                assert!(c["ms"].as_i64().unwrap().abs_diff(2000) < 50);
            } else if name.starts_with("Vertical · ") {
                assert_eq!(c["trimmed"], true);
                assert!(c["ms"].as_i64().unwrap().abs_diff(3000) < 50);
            } else if name.starts_with("GIF · ") {
                assert_eq!(c["trimmed"], true);
                assert_eq!(c["kind"], "image");
            }
        }
        assert_eq!(trims, 2);
        assert_eq!(fs::read(clip["path"].as_str().unwrap()).unwrap(), original);
        let path = clip["path"].clone();
        library::favorite(&json!({"names":[clip["file"]],"on":true})).unwrap();
        let renamed = library::rename(&json!({"path":path,"name":"Mejor jugada"})).unwrap();
        assert!(
            renamed["path"]
                .as_str()
                .unwrap()
                .ends_with("Mejor jugada.mp4")
        );
        assert!(library::rename(&json!({"path":renamed["path"],"name":"../fuera"})).is_err());
        let after = media::scan().unwrap();
        let fav = after["clips"]
            .as_array()
            .unwrap()
            .iter()
            .find(|c| c["fav"] == true)
            .unwrap();
        assert_eq!(fav["file"], "Mejor jugada.mp4");
        let saved = after["clips"]
            .as_array()
            .unwrap()
            .iter()
            .find(|c| c["fav"] == false)
            .unwrap();
        let saved = Path::new(saved["path"].as_str().unwrap());
        assert_eq!(library::enforce(&json!({"library":{"limit":0}}), saved), 0);
        let index = videos().parent().unwrap().join("library.json");
        let backup = fs::read(&index).unwrap();
        fs::write(&index, b"{").unwrap();
        assert!(library::tag(saved, &json!({"name":"Test"})).is_err());
        assert_eq!(library::trim_to(1, saved), 0);
        fs::write(&index, backup).unwrap();
        // Con un límite imposible de cumplir, el favorito y el último clip deben
        // sobrevivir.
        assert_eq!(library::trim_to(1, saved), 3);
        assert!(saved.is_file());
        assert_eq!(
            library::trim_to(1, Path::new(renamed["path"].as_str().unwrap())),
            1
        );
        let left = media::scan().unwrap();
        assert_eq!(left["clips"][0]["file"], "Mejor jugada.mp4");
        assert_eq!(left["clips"].as_array().unwrap().len(), 1);
        fs::remove_dir_all(videos().parent().unwrap()).unwrap();
    }
    #[test]
    fn library_settings() {
        let mut opts = json!({"seconds":30,"fps":60,"size":"1920x1080"});
        migrate(&mut opts);
        assert!(check(&opts).is_ok());
        opts["library"]["limit"] = json!(7);
        assert!(check(&opts).is_err());
        let mut new = settings();
        let old = new.clone();
        new["library"]["limit"] = json!(50);
        new["feedback"]["sound"] = json!(false);
        assert!(!restart_needed(&old, &new));
        new["audio"]["split"] = json!(true);
        assert!(restart_needed(&old, &new));
    }
}
