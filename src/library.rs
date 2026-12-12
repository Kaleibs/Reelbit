//! Los archivos son la biblioteca. En library.json guardamos lo que no se puede deducir
//! del vídeo, como el juego y los favoritos. Al renombrar un clip también hay que mover su
//! ficha.
use super::*;
use std::time::{SystemTime, UNIX_EPOCH};

fn file() -> PathBuf {
    if cfg!(test) {
        return videos().parent().unwrap().join("library.json");
    }
    config().with_file_name("library.json")
}

// Si falla la lectura, no sabemos qué archivos son favoritos. Mejor saltarse la limpieza.
fn read_library() -> Result<Value> {
    let empty = json!({"favorites":[], "games":{}});
    let bytes = match fs::read(file()) {
        Ok(bytes) => bytes,
        Err(e) if e.kind() == std::io::ErrorKind::NotFound => return Ok(empty),
        Err(e) => return Err(e.to_string()),
    };
    serde_json::from_slice::<Value>(&bytes)
        .ok()
        .filter(|lib| {
            lib["favorites"]
                .as_array()
                .is_some_and(|a| a.iter().all(Value::is_string))
                && lib["games"].is_object()
        })
        .ok_or_else(|| "No se pudieron leer los favoritos de Reelbit. Revisa library.json.".into())
}

pub fn load() -> Value {
    read_library().unwrap_or_else(|_| json!({"favorites":[], "games":{}}))
}

fn store(lib: &Value) -> Result<()> {
    let f = file();
    fs::create_dir_all(f.parent().unwrap()).map_err(|e| e.to_string())?;
    let temp = f.with_extension(format!("{}.new", std::process::id()));
    fs::write(&temp, lib.to_string())
        .and_then(|_| fs::rename(&temp, &f))
        .map_err(|e| e.to_string())
}

pub fn name_of(p: &Path) -> String {
    p.file_name()
        .unwrap_or_default()
        .to_string_lossy()
        .into_owned()
}

pub fn is_favorite(lib: &Value, name: &str) -> bool {
    lib["favorites"]
        .as_array()
        .is_some_and(|a| a.iter().any(|x| x == name))
}

fn forget(lib: &mut Value, name: &str) {
    if let Some(list) = lib["favorites"].as_array_mut() {
        list.retain(|x| x != name);
    }
    if let Some(games) = lib["games"].as_object_mut() {
        games.remove(name);
    }
}

/// Comprueba que cada ruta pertenezca a la biblioteca antes de modificar nada.
fn items(d: &Value) -> Result<Vec<PathBuf>> {
    let list = d["paths"].as_array().ok_or("Elige algún archivo.")?;
    let mut out = vec![];
    for p in list {
        let p = PathBuf::from(p.as_str().ok_or("Archivo no válido.")?);
        if p.parent() != Some(&videos()) || !p.is_file() || !media::listed(&p) {
            return Err("Ya no se encuentra el archivo.".into());
        }
        out.push(p);
    }
    if out.is_empty() {
        return Err("Elige algún archivo.".into());
    }
    Ok(out)
}

pub fn favorite(d: &Value) -> Result<Value> {
    let names: Vec<&str> = d["names"]
        .as_array()
        .ok_or("Elige algún clip.")?
        .iter()
        .filter_map(Value::as_str)
        .collect();
    let on = d["on"] == true;
    let mut lib = read_library()?;
    let list = lib["favorites"].as_array_mut().unwrap();
    for name in names {
        if name.is_empty() || name.contains('/') {
            return Err("Archivo no válido.".into());
        }
        list.retain(|x| x != name);
        if on {
            list.push(json!(name));
        }
    }
    store(&lib)?;
    Ok(Value::Null)
}

/// Para un borrado manual usamos la papelera del escritorio, incluso en otras unidades.
pub fn trash(d: &Value) -> Result<Value> {
    let paths = items(d)?;
    let mut lib = read_library()?;
    let mut moved = 0;
    for p in &paths {
        let ok = Command::new("gio")
            .arg("trash")
            .arg(p)
            .status()
            .is_ok_and(|s| s.success());
        if ok {
            forget(&mut lib, &name_of(p));
            moved += 1;
        }
    }
    store(&lib)?;
    match moved {
        0 => {
            Err("No se pudo mover a la papelera. Comprueba que gio (glib2) está instalado.".into())
        }
        n if n < paths.len() => Err("Algunos archivos no se pudieron mover a la papelera.".into()),
        n => Ok(json!(n)),
    }
}

pub fn rename(d: &Value) -> Result<Value> {
    let p = items(&json!({"paths":[d["path"].clone()]}))?.remove(0);
    let wanted = d["name"].as_str().unwrap_or_default().trim();
    if wanted.is_empty()
        || wanted.starts_with('.')
        || wanted.contains(['/', '\0', '\n', '\r'])
        || wanted.chars().count() > 120
    {
        return Err("Usa un nombre sin barras y de hasta 120 caracteres.".into());
    }
    if p.file_stem().is_some_and(|s| s == wanted) {
        return Ok(json!({"path":p,"url":media::url(&p)}));
    }
    let ext = p
        .extension()
        .unwrap_or_default()
        .to_string_lossy()
        .into_owned();
    let dest = media::unique(wanted, &ext);
    let mut lib = read_library()?;
    fs::rename(&p, &dest).map_err(|e| e.to_string())?;
    let (old, new) = (name_of(&p), name_of(&dest));
    if is_favorite(&lib, &old) {
        let list = lib["favorites"].as_array_mut().unwrap();
        list.retain(|x| x != old.as_str());
        list.push(json!(new));
    }
    if let Some(game) = lib["games"].as_object_mut().unwrap().remove(&old) {
        lib["games"][new.as_str()] = game;
    }
    store(&lib)?;
    Ok(json!({"path":dest,"url":media::url(&dest),"file":new,
        "name":dest.file_stem().unwrap_or_default().to_string_lossy()}))
}

/// La copia hereda el juego. Solo conserva los nombres de pista si no se han mezclado.
pub fn inherit(from: &Path, to: &Path, tracks: bool) {
    let Ok(mut lib) = read_library() else { return };
    let mut info = lib["games"][name_of(from).as_str()].clone();
    if let Some(o) = info.as_object_mut() {
        if !tracks {
            o.remove("tracks");
        }
        if !o.is_empty() {
            lib["games"][name_of(to).as_str()] = info;
            let _ = store(&lib);
        }
    }
}

fn files() -> Vec<(SystemTime, u64, PathBuf)> {
    let Ok(dir) = fs::read_dir(videos()) else {
        return vec![];
    };
    dir.flatten()
        .filter(|e| !e.file_name().to_string_lossy().starts_with('.'))
        .filter(|e| media::listed(&e.path()))
        .filter_map(|e| {
            let m = e.metadata().ok().filter(|m| m.is_file())?;
            Some((m.modified().unwrap_or(UNIX_EPOCH), m.len(), e.path()))
        })
        .collect()
}

/// El límite automático necesita liberar espacio real. Se borran primero los archivos más
/// antiguos, salvo los favoritos y el que acabamos de guardar. La papelera seguiría
/// ocupando sitio en el mismo disco.
pub fn enforce(opts: &Value, saved: &Path) -> usize {
    match opts["library"]["limit"].as_u64().unwrap_or(0) {
        0 => 0,
        gb => trim_to(gb.saturating_mul(1_000_000_000), saved),
    }
}
pub fn trim_to(limit: u64, saved: &Path) -> usize {
    let mut all = files();
    let mut total: u64 = all.iter().map(|f| f.1).sum();
    all.sort_by_key(|f| f.0);
    let Ok(mut lib) = read_library() else {
        return 0;
    };
    let mut removed = 0;
    for (_, len, p) in all {
        if total <= limit {
            break;
        }
        let name = name_of(&p);
        if p == saved || is_favorite(&lib, &name) {
            continue;
        }
        if fs::remove_file(&p).is_ok() {
            total -= len;
            forget(&mut lib, &name);
            removed += 1;
        }
    }
    if removed > 0 {
        let _ = store(&lib);
    }
    removed
}

/// Algunas versiones del grabador tardan en publicar el archivo. Esperamos un poco y
/// descartamos las capturas de pantalla para no etiquetar por error la última imagen.
pub fn newest(since: SystemTime) -> Option<PathBuf> {
    for _ in 0..10 {
        let found = files()
            .into_iter()
            .filter(|f| f.0 >= since && media::video(&f.2))
            .max_by_key(|f| f.0)
            .map(|f| f.2);
        if found.is_some() {
            return found;
        }
        std::thread::sleep(Duration::from_millis(200));
    }
    None
}

/// Ventana que tenía el foco al pulsar el atajo.
pub fn active_game() -> Option<Value> {
    let out = Command::new("hyprctl")
        .args(["activewindow", "-j"])
        .output()
        .ok()?;
    game_in(&serde_json::from_slice(&out.stdout).ok()?)
}

/// Steam nos da el identificador del juego en la clase de ventana. También contamos
/// gamescope y las ventanas a pantalla completa. Hyprland puede indicar pantalla completa
/// con un booleano o un número, según la versión.
fn game_in(w: &Value) -> Option<Value> {
    let class = w["class"].as_str().unwrap_or_default();
    if class.is_empty() || class.eq_ignore_ascii_case("reelbit") {
        return None;
    }
    let appid = class
        .strip_prefix("steam_app_")
        .and_then(|n| n.parse::<u64>().ok());
    let fullscreen = w["fullscreen"]
        .as_u64()
        .map(|mode| mode > 0)
        .or(w["fullscreen"].as_bool())
        .unwrap_or(false);
    if appid.is_none() && !fullscreen && !class.eq_ignore_ascii_case("gamescope") {
        return None;
    }
    game_from(
        class,
        w["initialTitle"].as_str(),
        w["title"].as_str(),
        appid,
    )
}

fn game_from(
    class: &str,
    first: Option<&str>,
    title: Option<&str>,
    appid: Option<u64>,
) -> Option<Value> {
    let name = [first, title]
        .into_iter()
        .flatten()
        .map(str::trim)
        .find(|t| !t.is_empty())
        .unwrap_or(class);
    let name: String = name.chars().take(60).collect();
    Some(json!({"name":name,"appid":appid}))
}

pub fn tag(path: &Path, game: &Value) -> Result<()> {
    let mut lib = read_library()?;
    lib["games"][name_of(path).as_str()] = game.clone();
    store(&lib)
}

/// Buscamos la portada en la caché local de Steam, sin descargar nada.
pub fn cover(appid: u64) -> Option<PathBuf> {
    let roots = [
        home().join(".local/share/Steam"),
        home().join(".steam/steam"),
        home().join(".var/app/com.valvesoftware.Steam/.local/share/Steam"),
    ];
    for root in roots {
        let cache = root.join("appcache/librarycache");
        for f in [
            cache.join(format!("{appid}_header.jpg")),
            cache.join(format!("{appid}/header.jpg")),
            cache.join(format!("{appid}_library_600x900.jpg")),
        ] {
            if f.is_file() {
                return Some(f);
            }
        }
        if let Ok(dirs) = fs::read_dir(cache.join(appid.to_string())) {
            for e in dirs.flatten() {
                let f = e.path().join("header.jpg");
                if f.is_file() {
                    return Some(f);
                }
            }
        }
    }
    None
}

#[cfg(test)]
mod tests {
    use super::*;
    #[test]
    fn steam_and_native_games() {
        let g = game_from(
            "steam_app_730",
            Some("Counter-Strike 2"),
            Some("x"),
            Some(730),
        )
        .unwrap();
        assert_eq!(g, json!({"name":"Counter-Strike 2","appid":730}));
        let g = game_from("factorio", Some("  "), Some("Factorio 2.0"), None).unwrap();
        assert_eq!(g["name"], "Factorio 2.0");
        assert_eq!(game_from("osu", None, None, None).unwrap()["name"], "osu");
    }
    #[test]
    fn only_games_are_tagged() {
        let steam =
            json!({"class":"steam_app_730","initialTitle":"Counter-Strike 2","fullscreen":0});
        assert_eq!(game_in(&steam).unwrap()["appid"], 730);
        let chat = json!({"class":"discord","title":"Discord","fullscreen":0});
        assert!(game_in(&chat).is_none());
        let full = json!({"class":"factorio","initialTitle":"Factorio","fullscreen":2});
        assert_eq!(game_in(&full).unwrap()["name"], "Factorio");
        let old = json!({"class":"osu!","title":"osu!","fullscreen":true});
        assert!(game_in(&old).is_some());
        assert!(game_in(&json!({"class":"reelbit","fullscreen":2})).is_none());
    }
}
