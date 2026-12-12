use super::*;
use percent_encoding::{NON_ALPHANUMERIC, percent_decode_str, percent_encode};
use std::collections::HashMap;
use std::hash::{DefaultHasher, Hash, Hasher};
use std::process::Stdio;
use std::time::{SystemTime, UNIX_EPOCH};

/// Límites para compartir en MB. El cero permite exportar sin límite.
const SHARE_LIMITS: [u64; 4] = [0, 10, 50, 500];

pub fn url(path: &Path) -> String {
    let encoded = percent_encode(path.as_os_str().as_encoded_bytes(), NON_ALPHANUMERIC)
        .to_string()
        .replace("%2F", "/");
    format!("file://{encoded}")
}
pub fn video(path: &Path) -> bool {
    matches!(
        path.extension()
            .unwrap_or_default()
            .to_string_lossy()
            .to_lowercase()
            .as_str(),
        "mp4" | "mkv" | "mov" | "webm" | "m4v"
    )
}
fn image(path: &Path) -> bool {
    matches!(
        path.extension()
            .unwrap_or_default()
            .to_string_lossy()
            .to_lowercase()
            .as_str(),
        "png" | "jpg" | "jpeg" | "webp" | "gif"
    )
}
/// Formatos que aparecen en la galería.
pub fn listed(path: &Path) -> bool {
    video(path) || image(path)
}
fn cache() -> PathBuf {
    if cfg!(test) {
        return videos().parent().unwrap().join("cache");
    }
    home().join(".cache/reelbit")
}
// Al reemplazar un vídeo con otro del mismo nombre, la fecha o el tamaño
// cambian la clave. Así no se queda la miniatura del vídeo anterior.
fn key(path: &Path, info: &fs::Metadata) -> String {
    let mut hash = DefaultHasher::new();
    path.hash(&mut hash);
    info.len().hash(&mut hash);
    info.modified().ok().hash(&mut hash);
    format!("{:x}", hash.finish())
}
fn inspect(path: &Path) -> Option<Value> {
    let out = Command::new("ffprobe")
        .args([
            "-v",
            "error",
            "-show_entries",
            "format=duration:stream=codec_type,height",
            "-of",
            "json",
        ])
        .arg(path)
        .output()
        .ok()?;
    let info: Value = serde_json::from_slice(&out.stdout).ok()?;
    let streams = info["streams"].as_array()?;
    let h = streams.iter().find(|s| s["codec_type"] == "video")?["height"].as_u64()?;
    let tracks = streams
        .iter()
        .filter(|s| s["codec_type"] == "audio")
        .count();
    if image(path) {
        return Some(json!({"ms":0,"height":h,"tracks":0}));
    }
    let ms = (info["format"]["duration"].as_str()?.parse::<f64>().ok()? * 1000.).round() as u64;
    if ms == 0 {
        return None;
    }
    Some(json!({"ms":ms,"height":h,"tracks":tracks}))
}
fn ffmpeg() -> Command {
    let mut cmd = Command::new("ffmpeg");
    cmd.args([
        "-nostdin",
        "-hide_banner",
        "-loglevel",
        "error",
        "-threads",
        "2",
        "-filter_threads",
        "1",
    ]);
    cmd
}
/// Consultamos la ruta real de los clips por si vive en otra unidad. Para grabar solo
/// cuenta el espacio disponible para este usuario.
pub fn disk(path: &Path) -> Option<Value> {
    let v = rustix::fs::statvfs(path).ok()?;
    let total = v.f_blocks.checked_mul(v.f_frsize)?;
    let free = v.f_bfree.min(v.f_blocks) * v.f_frsize;
    let available = v.f_bavail.min(v.f_bfree).min(v.f_blocks) * v.f_frsize;
    (total > 0).then(|| json!({"total":total,"available":available,"used":total-free}))
}

/// La caché contiene miniaturas, líneas de tiempo y metadatos. La contamos al abrir
/// Biblioteca para evitar recorrerla en cada actualización del espacio libre.
pub fn cache_bytes() -> Option<u64> {
    let mut total = 0u64;
    for entry in fs::read_dir(cache()).ok()? {
        let info = entry.ok()?.metadata().ok()?;
        if info.is_file() {
            total = total.checked_add(info.len())?;
        }
    }
    Some(total)
}

pub fn scan() -> Result<Value> {
    fs::create_dir_all(cache()).map_err(|e| e.to_string())?;
    let lib = library::load();
    let mut covers: HashMap<u64, Value> = HashMap::new();
    let mut clips = vec![];
    let mut skipped = 0;
    let mut library_bytes = 0u64;
    for entry in fs::read_dir(videos()).map_err(|e| e.to_string())?.flatten() {
        let path = entry.path();
        let still = image(&path);
        if !(video(&path) || still)
            || entry.file_name().to_string_lossy().starts_with('.')
            || !path.is_file()
        {
            continue;
        }
        let Ok(info) = entry.metadata() else { continue };
        if !info.is_file() {
            continue;
        }
        // Aunque ffprobe todavía no pueda leer el archivo, ya ocupa espacio.
        library_bytes += info.len();
        let id = key(&path, &info);
        let meta = cache().join(format!("{id}.json"));
        let thumb = cache().join(format!("{id}.jpg"));
        let data = fs::read(&meta)
            .ok()
            .and_then(|b| serde_json::from_slice::<Value>(&b).ok());
        let Some(data) = data.or_else(|| inspect(&path)) else {
            skipped += 1;
            continue;
        };
        if !meta.exists() {
            let _ = fs::write(&meta, data.to_string());
        }
        if !thumb.exists() {
            let at = (data["ms"].as_f64().unwrap_or(0.) / 4000.).min(5.);
            let _ = ffmpeg()
                .args(["-ss", &at.to_string(), "-i"])
                .arg(&path)
                .args(["-frames:v", "1", "-vf", "scale=480:-2", "-q:v", "4", "-n"])
                .arg(&thumb)
                .status();
        }
        let name = path.file_stem().unwrap().to_string_lossy();
        let file = library::name_of(&path);
        let game_info = &lib["games"][file.as_str()];
        let game = if game_info["name"].is_string() {
            json!({"name":game_info["name"],"appid":game_info["appid"]})
        } else {
            Value::Null
        };
        let cover = game["appid"].as_u64().map_or(Value::Null, |id| {
            covers
                .entry(id)
                .or_insert_with(|| library::cover(id).map_or(Value::Null, |c| json!(url(&c))))
                .clone()
        });
        let date = info
            .modified()
            .unwrap_or(UNIX_EPOCH)
            .duration_since(UNIX_EPOCH)
            .unwrap_or_default()
            .as_millis();
        let trimmed = ["Recorte · ", "Compartir · ", "Vertical · ", "GIF · "]
            .iter()
            .any(|prefix| name.starts_with(prefix));
        clips.push(json!({"id":id,"name":name,"kind":if still {"image"} else {"video"},
            "trimmed":trimmed,"path":path,"url":url(&path),
            "thumb":url(&thumb),"size":info.len(),"ms":data["ms"],"res":data["height"],"date":date,
            "tracks":data["tracks"],"file":file,"fav":library::is_favorite(&lib, &file),"game":game,"cover":cover,
            "trackNames":game_info["tracks"]}));
    }
    clips.sort_by_key(|x| std::cmp::Reverse(x["date"].as_u64()));
    Ok(json!({"clips":clips,"skipped":skipped,"libraryBytes":library_bytes}))
}
fn selected(d: &Value) -> Result<PathBuf> {
    let p = PathBuf::from(d["path"].as_str().ok_or("Elige un clip.")?);
    if p.parent() != Some(&videos()) || !p.is_file() || !video(&p) {
        return Err("Ya no se encuentra el clip.".into());
    }
    Ok(p)
}
fn picture(d: &Value) -> Result<PathBuf> {
    let p = PathBuf::from(d["path"].as_str().ok_or("Elige una captura.")?);
    if p.parent() != Some(&videos()) || !p.is_file() || !image(&p) {
        return Err("Ya no se encuentra la captura.".into());
    }
    Ok(p)
}
/// Los gestores de archivos y las aplicaciones de chat esperan una lista de enlaces para
/// pegar archivos adjuntos.
pub fn copy_files(paths: &[PathBuf]) -> Result<()> {
    let list: String = paths.iter().map(|p| url(p) + "\r\n").collect();
    let mut child = Command::new("wl-copy")
        .args(["--type", "text/uri-list"])
        .stdin(Stdio::piped())
        .spawn()
        .map_err(|_| "Instala wl-clipboard para copiar archivos.")?;
    child
        .stdin
        .take()
        .unwrap()
        .write_all(list.as_bytes())
        .map_err(|e| e.to_string())?;
    if !child.wait().is_ok_and(|s| s.success()) {
        return Err("No se pudo copiar.".into());
    }
    Ok(())
}
pub fn copy_paths(d: &Value) -> Result<Value> {
    let mut paths = vec![];
    for p in d["paths"].as_array().ok_or("Elige algún archivo.")? {
        let p = PathBuf::from(p.as_str().ok_or("Archivo no válido.")?);
        if p.parent() != Some(&videos()) || !p.is_file() || !listed(&p) {
            return Err("Ya no se encuentra el archivo.".into());
        }
        paths.push(p);
    }
    copy_files(&paths)?;
    Ok(Value::Null)
}
/// En Wayland, wl-copy se queda sirviendo la captura hasta que se copie otra cosa.
pub fn copy(d: &Value) -> Result<Value> {
    let p = picture(d)?;
    let file = fs::File::open(&p).map_err(|e| e.to_string())?;
    let mime = if p.extension().is_some_and(|e| e.eq_ignore_ascii_case("png")) {
        "image/png"
    } else {
        "image/jpeg"
    };
    let ok = Command::new("wl-copy")
        .args(["--type", mime])
        .stdin(file)
        .status()
        .map_err(|_| "Instala wl-clipboard para copiar capturas.")?;
    if !ok.success() {
        return Err("No se pudo copiar la captura.".into());
    }
    Ok(Value::Null)
}
fn focused_monitor() -> Option<String> {
    let out = Command::new("hyprctl")
        .args(["monitors", "-j"])
        .output()
        .ok()?;
    let list: Value = serde_json::from_slice(&out.stdout).ok()?;
    list.as_array()?.iter().find(|m| m["focused"] == true)?["name"]
        .as_str()
        .map(str::to_owned)
}
/// Guarda en PNG el monitor que tiene el foco del teclado.
pub fn shot() -> Result<PathBuf> {
    let stamp = Command::new("date")
        .arg("+%Y-%m-%d_%H-%M-%S")
        .output()
        .ok()
        .map(|o| String::from_utf8_lossy(&o.stdout).trim().to_owned())
        .filter(|s| !s.is_empty())
        .ok_or("No se pudo leer la hora del sistema.")?;
    fs::create_dir_all(videos()).map_err(|e| e.to_string())?;
    let dest = unique(&format!("Captura_{stamp}"), "png");
    let part = partial();
    let mut cmd = Command::new("grim");
    cmd.args(["-t", "png"]);
    if let Some(monitor) = focused_monitor() {
        cmd.args(["-o", &monitor]);
    }
    let status = cmd
        .arg(&part)
        .status()
        .map_err(|_| "Instala grim para hacer capturas de pantalla.")?;
    if !status.success() || !part.is_file() {
        let _ = fs::remove_file(&part);
        return Err("No se pudo capturar la pantalla.".into());
    }
    publish(&part, &dest)?;
    Ok(dest)
}
pub fn frames(d: &Value) -> Result<Value> {
    let p = selected(d)?;
    let id = key(&p, &fs::metadata(&p).map_err(|e| e.to_string())?);
    let dst = cache().join(format!("{id}-timeline.jpg"));
    if !dst.exists() {
        let secs = d["ms"].as_f64().unwrap_or_default() / 1000.;
        if secs <= 0. || secs > 600. {
            return Ok(Value::Null);
        }
        let filter = format!(
            "fps={}/{}:start_time=0,scale=144:80:force_original_aspect_ratio=increase,crop=144:80,tpad=stop_mode=clone:stop=10,tile=10x1",
            10., secs
        );
        let result = ffmpeg()
            .args(["-skip_frame", "nokey", "-i"])
            .arg(&p)
            .args(["-vf", &filter, "-frames:v", "1", "-q:v", "4", "-y"])
            .arg(&dst)
            .status();
        if !result.is_ok_and(|s| s.success()) || !dst.exists() {
            return Ok(Value::Null);
        }
    }
    Ok(json!({"id":id,"url":url(&dst)}))
}
pub fn unique(name: &str, ext: &str) -> PathBuf {
    let short: String = name.chars().take(120).collect();
    let mut p = videos().join(format!("{short}.{ext}"));
    for i in 2.. {
        if !p.exists() {
            break;
        }
        p = videos().join(format!("{short} ({i}).{ext}"))
    }
    p
}
// El archivo temporal no debe aparecer en la galería a mitad de una exportación.
fn publish(part: &Path, dest: &Path) -> Result<Value> {
    let result = fs::hard_link(part, dest);
    let _ = fs::remove_file(part);
    result.map_err(|e| e.to_string())?;
    Ok(json!(url(dest)))
}
fn partial() -> PathBuf {
    videos().join(format!(
        ".reelbit-{}-{}.tmp",
        std::process::id(),
        SystemTime::now()
            .duration_since(UNIX_EPOCH)
            .unwrap()
            .as_nanos()
    ))
}
pub fn import(d: &Value) -> Result<Value> {
    let link = d
        .as_str()
        .and_then(|s| s.strip_prefix("file://"))
        .ok_or("Elige un archivo local.")?;
    let path = PathBuf::from(percent_decode_str(link).decode_utf8_lossy().as_ref());
    if !(video(&path) || image(&path)) || !path.is_file() || inspect(&path).is_none() {
        return Err("No se pudo leer el archivo.".into());
    }
    if path.parent() == Some(&videos()) {
        return Ok(d.clone());
    }
    let dest = unique(
        &path.file_stem().unwrap().to_string_lossy(),
        &path.extension().unwrap().to_string_lossy(),
    );
    let part = partial();
    if let Err(e) = fs::copy(&path, &part) {
        let _ = fs::remove_file(&part);
        return Err(e.to_string());
    }
    publish(&part, &dest)
}
/// El recorte conserva las pistas y sus volúmenes. Al compartir las mezclamos porque
/// muchos reproductores solo leen la primera.
///
/// En vertical, crop indica cuánto desplazamos el marco de izquierda a derecha, de 0 a 1.
/// Si hay un límite de tamaño, ajustamos la tasa y, si hace falta, la resolución.
pub fn export(d: &Value) -> Result<Value> {
    let p = selected(d)?;
    let info = inspect(&p).ok_or("No se puede leer el clip.")?;
    let total = info["ms"].as_u64().unwrap_or(0);
    let tracks = info["tracks"].as_u64().unwrap_or(1) as usize;
    let height = info["height"].as_u64().unwrap_or(1080);
    let from = d["from"].as_u64().ok_or("Inicio inválido")?;
    let to = d["to"].as_u64().ok_or("Final inválido")?.min(total);
    if to.saturating_sub(from) < 100 {
        return Err("Selecciona al menos 0,1 s.".into());
    }
    let secs = (to - from) as f64 / 1000.;
    let format = d["format"].as_str().unwrap_or("original");
    let limit = d["limit"].as_u64().unwrap_or(0);
    if !["original", "vertical", "gif"].contains(&format) || !SHARE_LIMITS.contains(&limit) {
        return Err("Formato de exportación no válido.".into());
    }
    let gif = format == "gif";
    let vertical = format == "vertical";
    let sized = limit > 0 && !gif;
    if gif && secs > 20. {
        return Err("Un GIF puede durar hasta 20 s. Acorta el recorte.".into());
    }
    let crop = d["crop"].as_f64().unwrap_or(0.5).clamp(0., 1.);
    let volumes: Vec<f64> = (0..tracks)
        .map(|i| d["volumes"][i].as_f64().unwrap_or(1.).clamp(0., 2.))
        .collect();
    let stem = p.file_stem().unwrap().to_string_lossy();
    let base: String = stem
        .strip_prefix("Recorte · ")
        .unwrap_or(&stem)
        .chars()
        .take(55)
        .collect();
    let prefix = match (format, sized) {
        ("gif", _) => "GIF",
        ("vertical", _) => "Vertical",
        (_, true) => "Compartir",
        _ => "Recorte",
    };
    let dest = unique(
        &format!("{prefix} · {base}"),
        if gif { "gif" } else { "mp4" },
    );
    let part = partial();
    let mut too_big = false;
    let attempts: &[f64] = if sized { &[0.92, 0.78] } else { &[1.] };
    for &factor in attempts {
        // Presupuesto de vídeo y audio en kbit/s para que el archivo quepa.
        let budget = if sized {
            let kbps = limit as f64 * 8000. * factor / secs;
            let audio = if tracks > 0 {
                (kbps / 6.).clamp(32., 128.)
            } else {
                0.
            };
            let video = kbps - audio;
            if video < 150. {
                return Err(format!(
                    "No cabe en {limit} MB. Acorta el recorte o elige un tamaño mayor."
                ));
            }
            Some((video as u64, audio as u64))
        } else {
            None
        };
        let mut filters = vec![];
        if vertical {
            // Si el vídeo ya es 9:16 o más estrecho, aprovechamos todo el ancho.
            filters.push(format!(
                "crop=w=trunc(min(iw/ih\\,9/16)*ih/2)*2:h=ih:x=(iw-ow)*{crop:.3}:y=0"
            ));
        }
        if gif {
            let width = if vertical { 320 } else { 480 };
            filters.push(format!(
                "fps=15,scale={width}:-1:flags=lanczos,split[a][b];[a]palettegen[p];[b][p]paletteuse"
            ));
        } else {
            let cap = match budget {
                Some((v, _)) if v < 1200 => 480,
                Some((v, _)) if v < 2500 => 720,
                Some((v, _)) if v < 5000 => 1080,
                _ => u64::MAX,
            };
            if cap < height {
                filters.push(format!("scale=-2:{cap}"));
            }
            filters.push("pad=ceil(iw/2)*2:ceil(ih/2)*2".into());
        }
        let codecs: &[&str] = if gif {
            &["gif"]
        } else {
            &["h264_nvenc", "libx264"]
        };
        for &codec in codecs {
            let mut cmd = ffmpeg();
            cmd.args(["-ss", &format!("{:.3}", from as f64 / 1000.), "-i"])
                .arg(&p)
                .args([
                    "-t",
                    &format!("{secs:.3}"),
                    "-map",
                    "0:v:0",
                    "-vf",
                    &filters.join(","),
                ]);
            if gif || tracks == 0 {
                cmd.arg("-an");
            } else if tracks == 1 {
                cmd.args(["-map", "0:a:0", "-af", &format!("volume={:.2}", volumes[0])]);
            } else if format == "original" && !sized {
                for (i, v) in volumes.iter().enumerate() {
                    cmd.args([
                        "-map",
                        &format!("0:a:{i}"),
                        &format!("-filter:a:{i}"),
                        &format!("volume={v:.2}"),
                    ]);
                }
            } else {
                let mut graph = String::new();
                for (i, v) in volumes.iter().enumerate() {
                    graph += &format!("[0:a:{i}]volume={v:.2}[a{i}];");
                }
                let inputs: String = (0..tracks).map(|i| format!("[a{i}]")).collect();
                graph += &format!("{inputs}amix=inputs={tracks}:normalize=0[mix]");
                cmd.args(["-filter_complex", &graph, "-map", "[mix]"]);
            }
            if gif {
                cmd.args(["-f", "gif", "-y"]);
            } else {
                cmd.args(["-pix_fmt", "yuv420p", "-c:v", codec]);
                let rate = budget.map(|(v, _)| (format!("{v}k"), format!("{}k", v * 2)));
                match (codec, &rate) {
                    ("h264_nvenc", Some((v, buf))) => cmd.args([
                        "-preset", "p5", "-rc", "vbr", "-b:v", v, "-maxrate", v, "-bufsize", buf,
                    ]),
                    ("h264_nvenc", None) => cmd.args(["-preset", "p4", "-cq", "19", "-b:v", "0"]),
                    (_, Some((v, buf))) => cmd.args([
                        "-preset", "veryfast", "-b:v", v, "-maxrate", v, "-bufsize", buf,
                        "-threads", "3",
                    ]),
                    _ => cmd.args(["-preset", "veryfast", "-crf", "19", "-threads", "3"]),
                };
                if tracks > 0 {
                    let audio = budget.map_or(192, |b| b.1);
                    cmd.args(["-c:a", "aac", "-b:a", &format!("{audio}k")]);
                }
                cmd.args(["-movflags", "+faststart", "-f", "mp4", "-y"]);
            }
            let ok = cmd.arg(&part).status().is_ok_and(|s| s.success()) && inspect(&part).is_some();
            if !ok {
                let _ = fs::remove_file(&part);
                continue;
            }
            let size = fs::metadata(&part).map(|m| m.len()).unwrap_or(0);
            if sized && size > limit * 1_000_000 {
                let _ = fs::remove_file(&part);
                too_big = true;
                break;
            }
            let link = publish(&part, &dest)?;
            library::inherit(&p, &dest, format == "original" && !sized);
            if d["copy"] == true {
                let _ = copy_files(std::slice::from_ref(&dest));
            }
            return Ok(link);
        }
    }
    if too_big {
        return Err(format!(
            "No cabe en {limit} MB. Acorta el recorte o elige un tamaño mayor."
        ));
    }
    Err("No se pudo exportar. Comprueba el espacio disponible y el vídeo de origen.".into())
}
