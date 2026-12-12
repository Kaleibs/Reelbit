//! La mezcla vive en PipeWire y dura lo mismo que el servicio de captura. Cada dispositivo
//! tiene su propio flujo para poder subir la voz en el clip sin tocar lo que se oye por
//! los altavoces.
//!
//! Si se activa RNNoise, el micro pasa antes por el filtro. Con pistas separadas mandamos
//! una mezcla por dispositivo al grabador, en el mismo orden que verá el editor.
use super::*;
use std::collections::HashMap;
use std::process::{Child, Stdio};

const MIX: &str = "reelbit_capture_mix";
/// Prefijo de las mezclas individuales.
const TRACK: &str = "reelbit_track_";
/// Prefijo de los micrófonos virtuales con el ruido filtrado.
const CLEAN: &str = "reelbit_clean_";
const COMBINE: &str = "libpipewire-module-combine-stream";
const FILTER: &str = "libpipewire-module-filter-chain";
/// Umbral de detección de voz para cada nivel de RNNoise.
const STRENGTH: [f64; 3] = [40., 65., 85.];
/// Ganancia máxima respecto al volumen del dispositivo.
pub const MAX_LEVEL: f64 = 1.5;

pub fn migrate(opts: &mut Value) {
    if opts.get("audio").is_none() {
        let legacy = opts["sound"].as_u64().unwrap_or(1);
        opts["audio"] = json!({"output":if legacy==0{"none"}else{"default"},
            "input":if legacy==2{"default"}else{"none"}, "outputs":[], "inputs":[]});
    }
    if let Some(obj) = opts.as_object_mut() {
        obj.remove("sound");
    }
    let audio = &mut opts["audio"];
    if !audio.is_object() {
        return;
    }
    if !audio["levels"].is_object() {
        audio["levels"] = json!({});
    }
    if !audio["denoise"].is_array() {
        audio["denoise"] = json!([]);
    }
    if !audio["strength"].is_u64() {
        audio["strength"] = json!(1);
    }
    if !audio["split"].is_boolean() {
        audio["split"] = json!(false);
    }
}

fn split(config: &Value) -> bool {
    config["split"] == true
}

/// El paquete noise-suppression-for-voice instala este plugin LADSPA.
pub fn denoiser() -> Option<PathBuf> {
    let mut dirs: Vec<PathBuf> = env::var_os("LADSPA_PATH")
        .map(|p| env::split_paths(&p).collect())
        .unwrap_or_default();
    dirs.extend(
        [
            "/usr/lib/ladspa",
            "/usr/lib64/ladspa",
            "/usr/local/lib/ladspa",
        ]
        .map(PathBuf::from),
    );
    dirs.into_iter()
        .map(|d| d.join("librnnoise_ladspa.so"))
        .find(|p| p.is_file())
}

fn default_node(input: bool) -> Result<String> {
    let cmd = if input {
        "get-default-source"
    } else {
        "get-default-sink"
    };
    let out = Command::new("pactl")
        .arg(cmd)
        .output()
        .map_err(|e| e.to_string())?;
    let node = String::from_utf8_lossy(&out.stdout).trim().to_owned();
    if !out.status.success() || node.is_empty() || node.starts_with("reelbit_") {
        return Err("No se encuentra el dispositivo predeterminado.".into());
    }
    Ok(node)
}

pub fn devices() -> Result<Value> {
    let out = Command::new("pw-dump")
        .output()
        .map_err(|e| e.to_string())?;
    let nodes: Vec<Value> =
        serde_json::from_slice(&out.stdout).map_err(|_| "No se pudo consultar PipeWire.")?;
    let mut list = json!({"outputs":[],"inputs":[],"denoise":denoiser().is_some()});
    let defaults = [
        default_node(false).unwrap_or_default(),
        default_node(true).unwrap_or_default(),
    ];
    for node in &nodes {
        if node["type"] != "PipeWire:Interface:Node" {
            continue;
        }
        let p = &node["info"]["props"];
        let (key, i) = match p["media.class"].as_str() {
            Some("Audio/Sink") => ("outputs", 0),
            Some("Audio/Source" | "Audio/Source/Virtual") => ("inputs", 1),
            _ => continue,
        };
        let Some(id) = p["node.name"].as_str() else {
            continue;
        };
        if id.starts_with("reelbit_") || p["node.hidden"] == true {
            continue;
        }
        let label = p["node.description"]
            .as_str()
            .or(p["node.nick"].as_str())
            .unwrap_or(id);
        list[key]
            .as_array_mut()
            .unwrap()
            .push(json!({"id":id,"name":label,"defaultDevice":defaults[i]==id}));
    }
    for k in ["outputs", "inputs"] {
        list[k]
            .as_array_mut()
            .unwrap()
            .sort_by_key(|v| (v["defaultDevice"] != true, v["name"].to_string()));
    }
    Ok(list)
}

fn level(config: &Value, id: &str) -> f64 {
    config["levels"][id]
        .as_f64()
        .unwrap_or(1.)
        .clamp(0., MAX_LEVEL)
}

/// Micrófonos que pasan por el filtro antes de entrar en la mezcla.
fn denoised(config: &Value) -> Vec<&str> {
    if config["input"] == "none" {
        return vec![];
    }
    config["denoise"]
        .as_array()
        .map(|a| a.iter().filter_map(Value::as_str).collect())
        .unwrap_or_default()
}

/// Un volumen propio o un filtro requieren que el audio pase por la mezcla.
fn shaped(config: &Value) -> bool {
    let levels = config["levels"]
        .as_object()
        .is_some_and(|m| m.values().any(|v| v.as_f64() != Some(1.)));
    levels || !denoised(config).is_empty()
}

fn check_id(id: &str) -> Result<()> {
    if id.is_empty()
        || id.starts_with(['!', '~'])
        || id.starts_with("reelbit_")
        || id.contains(['\n', '\r', '\0'])
    {
        return Err("Dispositivo de audio no válido.".into());
    }
    Ok(())
}

fn check(config: &Value) -> Result<()> {
    if let Some(levels) = config.get("levels") {
        let levels = levels.as_object().ok_or("Volúmenes no válidos.")?;
        for (id, v) in levels {
            check_id(id)?;
            if !v.as_f64().is_some_and(|v| (0. ..=MAX_LEVEL).contains(&v)) {
                return Err("Volumen fuera de rango.".into());
            }
        }
    }
    if let Some(list) = config.get("denoise") {
        for id in list.as_array().ok_or("Reducción de ruido no válida.")? {
            check_id(id.as_str().ok_or("Reducción de ruido no válida.")?)?;
        }
    }
    if config.get("split").is_some_and(|v| !v.is_boolean()) {
        return Err("Opción de pistas no válida.".into());
    }
    if let Some(s) = config.get("strength") {
        if !s.as_u64().is_some_and(|s| s < STRENGTH.len() as u64) {
            return Err("Intensidad de reducción no válida.".into());
        }
    }
    Ok(())
}

#[derive(Debug, PartialEq)]
pub enum Plan {
    Silent,
    DefaultOutput,
    DefaultInput,
    /// Una mezcla compartida y un filtro por cada micrófono que lo necesite.
    Mix {
        combine: Value,
        filters: Vec<Value>,
    },
    /// Una mezcla por dispositivo para poder editar cada pista después.
    Split {
        tracks: Vec<Track>,
        filters: Vec<Value>,
    },
}

#[derive(Debug, PartialEq)]
pub struct Track {
    /// Fuente que escucha el grabador.
    pub node: String,
    /// El asterisco incluye todas las salidas, también las que se conecten después.
    pub device: String,
    pub combine: Value,
}

/// Nodos de entrada o de salida y propiedades de los flujos que aportan a la mezcla.
struct Side {
    matches: Vec<(Value, String)>,
    stream: Value,
}

impl Side {
    fn rule(&self, matches: Vec<Value>) -> Value {
        json!({"matches":matches,"actions":{"create-stream":self.stream}})
    }
}

fn combine(name: &str, description: &str, rules: Vec<Value>) -> Value {
    json!({
        "combine.mode":"source","node.name":name,"node.description":description,
        "combine.props":{"audio.position":["FL","FR"],"priority.session":1,"node.virtual":true},
        "stream.rules":rules
    })
}

/// PipeWire expone el audio filtrado de `mic` como una fuente nueva llamada `name`.
fn cleaner(plugin: &Path, mic: &str, name: &str, threshold: f64) -> Value {
    json!({
        "node.description": "Reelbit: micrófono sin ruido",
        "media.name": "Reelbit: micrófono sin ruido",
        "filter.graph": {"nodes": [{
            "type": "ladspa",
            "name": "rnnoise",
            "plugin": plugin.to_string_lossy(),
            "label": "noise_suppressor_mono",
            "control": {
                "VAD Threshold (%)": threshold,
                "VAD Grace Period (ms)": 200,
                "Retroactive VAD Grace (ms)": 0
            }
        }]},
        "capture.props": {
            "node.name": format!("{name}_in"),
            "target.object": mic,
            "node.passive": true,
            "node.dont-fallback": true,
            "audio.rate": 48000,
            "audio.channels": 1,
            "audio.position": ["MONO"]
        },
        "playback.props": {
            "node.name": name,
            "media.class": "Audio/Source",
            "node.virtual": true,
            "priority.session": 1,
            "audio.rate": 48000,
            "audio.channels": 1,
            "audio.position": ["MONO"],
            "reelbit.device": mic
        }
    })
}

struct Builder<'a> {
    config: &'a Value,
    plugin: Option<&'a Path>,
    filters: Vec<Value>,
}

impl Builder<'_> {
    fn side(&mut self, input: bool) -> Result<Option<Side>> {
        let config = self.config;
        let (key, ids, class) = if input {
            ("input", "inputs", "~Audio/Source(/Virtual)?$")
        } else {
            ("output", "outputs", "Audio/Sink")
        };
        let mut names = Vec::new();
        match config[key].as_str() {
            Some("none") => return Ok(None),
            Some("all") if !input => {}
            Some("default") => names.push(default_node(input)?),
            Some("selected") => {
                for id in config[ids]
                    .as_array()
                    .ok_or("Selección de audio no válida.")?
                {
                    names.push(id.as_str().ok_or("Dispositivo no válido.")?.to_owned());
                }
                if names.is_empty() {
                    return Err("Marca al menos un dispositivo o selecciona Ninguno.".into());
                }
            }
            _ => return Err("Modo de audio no válido.".into()),
        }
        let mut matches: Vec<(Value, String)> = Vec::new();
        if names.is_empty() {
            matches.push((json!({"media.class":"Audio/Sink"}), "*".into()));
        }
        let clean = denoised(config);
        for id in names {
            check_id(&id)?;
            let m = if input && clean.contains(&id.as_str()) {
                let plugin = self.plugin.ok_or(
                    "Instala noise-suppression-for-voice para reducir el ruido del micrófono.",
                )?;
                let name = format!("{CLEAN}{}", self.filters.len());
                let strength = config["strength"].as_u64().unwrap_or(1) as usize;
                self.filters
                    .push(cleaner(plugin, &id, &name, STRENGTH[strength.min(2)]));
                json!({"media.class":"Audio/Source","node.name":name})
            } else {
                json!({"media.class":class,"node.name":id})
            };
            if !matches.iter().any(|x| x.0 == m) {
                matches.push((m, id))
            }
        }
        let mut stream = json!({"reelbit.stream": key});
        if !input {
            stream["stream.capture.sink"] = json!(true);
        }
        Ok(Some(Side { matches, stream }))
    }
}

pub fn plan(config: &Value) -> Result<Plan> {
    plan_with(config, denoiser().as_deref())
}

fn plan_with(config: &Value, plugin: Option<&Path>) -> Result<Plan> {
    check(config)?;
    if !shaped(config) {
        match (config["output"].as_str(), config["input"].as_str()) {
            (Some("none"), Some("none")) => return Ok(Plan::Silent),
            (Some("default"), Some("none")) => return Ok(Plan::DefaultOutput),
            (Some("none"), Some("default")) => return Ok(Plan::DefaultInput),
            _ => {}
        }
    } else if config["output"] == "none" && config["input"] == "none" {
        return Ok(Plan::Silent);
    }
    let mut b = Builder {
        config,
        plugin,
        filters: vec![],
    };
    let sides: Vec<Side> = [b.side(false)?, b.side(true)?]
        .into_iter()
        .flatten()
        .collect();
    if split(config) {
        let mut tracks = vec![];
        for side in &sides {
            for (m, device) in &side.matches {
                let node = format!("{TRACK}{}", tracks.len());
                let combine = combine(&node, "Reelbit: pista", vec![side.rule(vec![m.clone()])]);
                tracks.push(Track {
                    node,
                    device: device.clone(),
                    combine,
                });
            }
        }
        return Ok(Plan::Split {
            tracks,
            filters: b.filters,
        });
    }
    let rules = sides
        .iter()
        .map(|s| s.rule(s.matches.iter().map(|m| m.0.clone()).collect()))
        .collect();
    Ok(Plan::Mix {
        combine: combine(MIX, "Reelbit: mezcla", rules),
        filters: b.filters,
    })
}

/// Los nombres se guardan en orden de grabación. Si desenchufas los cascos mañana, el
/// editor seguirá sabiendo qué pista era la suya.
pub fn track_names(config: &Value) -> Vec<String> {
    let Ok(Plan::Split { tracks, .. }) = plan(config) else {
        return vec![];
    };
    let list = devices().unwrap_or(json!({}));
    let name = |id: &str| {
        ["outputs", "inputs"]
            .iter()
            .flat_map(|k| list[k].as_array().cloned().unwrap_or_default())
            .find(|d| d["id"] == id)
            .and_then(|d| d["name"].as_str().map(str::to_owned))
            .unwrap_or_else(|| id.to_owned())
    };
    tracks
        .iter()
        .map(|t| {
            if t.device == "*" {
                "Todas las salidas".into()
            } else {
                name(&t.device)
            }
        })
        .collect()
}

fn source_exists(name: &str) -> bool {
    Command::new("pactl")
        .args(["list", "short", "sources"])
        .output()
        .is_ok_and(|r| {
            String::from_utf8_lossy(&r.stdout)
                .lines()
                .any(|line| line.split_whitespace().nth(1) == Some(name))
        })
}

/// El módulo sigue cargado mientras viva el proceso que devolvemos.
fn load(module: &str, args: &Value, name: &str) -> Result<Child> {
    let mut child = Command::new("pw-cli")
        .args(["-m", "load-module", module, &args.to_string()])
        .stdin(Stdio::null())
        .stdout(Stdio::null())
        .spawn()
        .map_err(|e| e.to_string())?;
    for _ in 0..40 {
        std::thread::sleep(Duration::from_millis(75));
        if child.try_wait().ok().flatten().is_some() {
            break;
        }
        if source_exists(name) {
            return Ok(child);
        }
    }
    let _ = child.kill();
    let _ = child.wait();
    Err(if module == FILTER {
        "PipeWire no pudo activar la reducción de ruido. Comprueba noise-suppression-for-voice."
    } else {
        "PipeWire no pudo preparar la mezcla de Reelbit."
    }
    .into())
}

pub fn stop(helpers: &mut Vec<Child>) {
    for child in helpers.iter_mut() {
        let _ = child.kill();
        let _ = child.wait();
    }
    helpers.clear();
}

/// Los ayudantes pertenecen al mismo grupo del servicio y se cierran con el grabador.
pub fn prepare(cmd: &mut Command, config: &Value) -> Result<Vec<Child>> {
    let mut helpers = Vec::new();
    let inputs = match plan(config)? {
        Plan::Silent => return Ok(helpers),
        Plan::DefaultOutput => vec!["default_output".to_string()],
        Plan::DefaultInput => vec!["default_input".to_string()],
        plan @ (Plan::Mix { .. } | Plan::Split { .. }) => {
            let (mixes, filters) = match plan {
                Plan::Mix { combine, filters } => (vec![(MIX.to_owned(), combine)], filters),
                Plan::Split { tracks, filters } => (
                    tracks.into_iter().map(|t| (t.node, t.combine)).collect(),
                    filters,
                ),
                _ => unreachable!(),
            };
            let mut jobs: Vec<(&str, &Value, String)> = filters
                .iter()
                .map(|f| {
                    let name = f["playback.props"]["node.name"]
                        .as_str()
                        .unwrap_or_default();
                    (FILTER, f, name.to_owned())
                })
                .collect();
            for (name, combine) in &mixes {
                jobs.push((COMBINE, combine, name.clone()));
            }
            for (module, args, name) in jobs {
                match load(module, args, &name) {
                    Ok(child) => helpers.push(child),
                    Err(e) => {
                        stop(&mut helpers);
                        return Err(e);
                    }
                }
            }
            match env::current_exe().and_then(|exe| {
                Command::new(exe)
                    .arg("--levels")
                    .stdin(Stdio::null())
                    .stdout(Stdio::null())
                    .spawn()
            }) {
                Ok(child) => helpers.push(child),
                Err(e) => eprintln!("Reelbit no podrá ajustar los volúmenes: {e}"),
            }
            mixes
                .iter()
                .map(|(name, _)| format!("device:{name}"))
                .collect()
        }
    };
    for input in inputs {
        cmd.args(["-a", &input]);
    }
    Ok(helpers)
}

/// Cruza cada flujo de la mezcla con el volumen elegido para su dispositivo.
fn targets(objects: &[Value], config: &Value) -> Vec<(u64, u64, f64)> {
    let props = |id: u64| {
        objects
            .iter()
            .find(|o| o["id"] == id)
            .map(|o| &o["info"]["props"])
    };
    let mut out = vec![];
    for o in objects {
        let p = &o["info"]["props"];
        if o["type"] != "PipeWire:Interface:Node" || p["reelbit.stream"].is_null() {
            continue;
        }
        let (Some(id), Some(serial)) = (o["id"].as_u64(), p["object.serial"].as_u64()) else {
            continue;
        };
        let source = objects
            .iter()
            .find(|l| l["type"] == "PipeWire:Interface:Link" && l["info"]["input-node-id"] == id)
            .and_then(|l| l["info"]["output-node-id"].as_u64())
            .and_then(props);
        let Some(src) = source else { continue };
        if let Some(device) = src["reelbit.device"].as_str().or(src["node.name"].as_str()) {
            out.push((id, serial, level(config, device)));
        }
    }
    out
}

/// Se ejecuta junto al grabador. Al mover una rueda cambia la ganancia sin perder el
/// búfer. Si conectas unos cascos a mitad de partida, entran en la siguiente pasada.
pub fn follow_levels() -> ! {
    let mut applied: HashMap<u64, f64> = HashMap::new();
    loop {
        let config = settings()["audio"].clone();
        let objects = Command::new("pw-dump")
            .output()
            .ok()
            .and_then(|out| serde_json::from_slice::<Vec<Value>>(&out.stdout).ok());
        if let Some(objects) = objects {
            let now = targets(&objects, &config);
            applied.retain(|serial, _| now.iter().any(|t| t.1 == *serial));
            for (id, serial, volume) in now {
                if applied.get(&serial) == Some(&volume) {
                    continue;
                }
                let ok = Command::new("wpctl")
                    .args(["set-volume", &id.to_string(), &format!("{volume:.3}")])
                    .status()
                    .is_ok_and(|s| s.success());
                if ok {
                    applied.insert(serial, volume);
                }
            }
        }
        std::thread::sleep(Duration::from_millis(1200));
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    fn mix(config: Value) -> (Value, Vec<Value>) {
        match plan_with(
            &config,
            Some(Path::new("/usr/lib/ladspa/librnnoise_ladspa.so")),
        )
        .unwrap()
        {
            Plan::Mix { combine, filters } => (combine, filters),
            other => panic!("se esperaba una mezcla: {other:?}"),
        }
    }
    #[test]
    fn legacy_does_not_enable_microphone() {
        let mut opts = json!({"sound":1});
        migrate(&mut opts);
        assert_eq!(plan(&opts["audio"]).unwrap(), Plan::DefaultOutput);
        assert_eq!(
            plan(&json!({"input":"none","output":"none"})).unwrap(),
            Plan::Silent
        );
        assert_eq!(
            plan(&json!({"input":"default","output":"none"})).unwrap(),
            Plan::DefaultInput
        );
    }
    #[test]
    fn mix_only_uses_selected_nodes() {
        let (m, filters) = mix(
            json!({"input":"selected","inputs":["mic","aux","mic"],"output":"selected","outputs":["headset"]}),
        );
        assert!(filters.is_empty());
        let r = &m["stream.rules"];
        assert_eq!(r[0]["matches"][0]["node.name"], "headset");
        assert_eq!(
            r[0]["actions"]["create-stream"]["stream.capture.sink"],
            true
        );
        assert_eq!(r[0]["actions"]["create-stream"]["reelbit.stream"], "output");
        assert_eq!(r[1]["actions"]["create-stream"]["reelbit.stream"], "input");
        assert_eq!(r[1]["matches"].as_array().unwrap().len(), 2);
        assert!(plan(&json!({"input":"selected","inputs":[],"output":"none"})).is_err());
    }
    #[test]
    fn split_gives_each_device_a_track() {
        let config = json!({"output":"selected","outputs":["game","chat"],"input":"selected",
            "inputs":["mic"],"denoise":["mic"],"strength":1,"split":true});
        let plugin = Path::new("/usr/lib/ladspa/librnnoise_ladspa.so");
        let Plan::Split { tracks, filters } = plan_with(&config, Some(plugin)).unwrap() else {
            panic!("se esperaban pistas separadas");
        };
        assert_eq!(filters.len(), 1);
        let devices: Vec<&str> = tracks.iter().map(|t| t.device.as_str()).collect();
        assert_eq!(devices, ["game", "chat", "mic"]);
        assert_eq!(tracks[2].node, format!("{TRACK}2"));
        let rule = &tracks[2].combine["stream.rules"][0];
        assert_eq!(
            rule["matches"],
            json!([{"media.class":"Audio/Source","node.name":format!("{CLEAN}0")}])
        );
        assert_eq!(rule["actions"]["create-stream"]["reelbit.stream"], "input");
        let plain = json!({"output":"default","input":"none","split":true});
        assert_eq!(plan_with(&plain, None).unwrap(), Plan::DefaultOutput);
        assert_eq!(
            plan(&json!({"output":"none","input":"none","split":true})).unwrap(),
            Plan::Silent
        );
    }
    #[test]
    fn all_outputs_excludes_mics() {
        let (m, _) = mix(json!({"output":"all","input":"none"}));
        assert_eq!(m["stream.rules"].as_array().unwrap().len(), 1);
        assert_eq!(
            m["stream.rules"][0]["matches"],
            json!([{"media.class":"Audio/Sink"}])
        );
    }
    #[test]
    fn levels_need_the_mix() {
        let config = json!({"output":"selected","outputs":["game"],"input":"none",
            "levels":{"game":0.4},"denoise":[],"strength":1});
        let (m, _) = mix(config);
        assert_eq!(m["stream.rules"][0]["matches"][0]["node.name"], "game");
        let flat = json!({"output":"none","input":"default","levels":{"mic":1.0},"denoise":[]});
        assert_eq!(plan(&flat).unwrap(), Plan::DefaultInput);
        let loud = json!({"output":"none","input":"none","levels":{"game":9.0}});
        assert!(plan(&loud).is_err());
    }
    #[test]
    fn denoised_mic_is_recorded_through_its_filter() {
        let (m, filters) = mix(
            json!({"output":"none","input":"selected","inputs":["mic","line"],
            "denoise":["mic"],"strength":2}),
        );
        assert_eq!(filters.len(), 1);
        let f = &filters[0];
        assert_eq!(f["capture.props"]["target.object"], "mic");
        assert_eq!(f["playback.props"]["reelbit.device"], "mic");
        assert_eq!(
            f["filter.graph"]["nodes"][0]["control"]["VAD Threshold (%)"],
            85.
        );
        let matches = &m["stream.rules"][0]["matches"];
        assert_eq!(matches[0]["node.name"], format!("{CLEAN}0"));
        assert_eq!(matches[1]["node.name"], "line");
        let missing =
            json!({"output":"none","input":"selected","inputs":["mic"],"denoise":["mic"]});
        assert!(plan_with(&missing, None).is_err());
        let off = json!({"output":"default","input":"none","denoise":["mic"]});
        assert_eq!(plan_with(&off, None).unwrap(), Plan::DefaultOutput);
    }
    #[test]
    fn streams_take_the_volume_of_their_device() {
        let dump = json!([
            {"id":40,"type":"PipeWire:Interface:Node","info":{"props":{"node.name":"game"}}},
            {"id":41,"type":"PipeWire:Interface:Node","info":{"props":{"node.name":"reelbit_clean_0","reelbit.device":"mic"}}},
            {"id":50,"type":"PipeWire:Interface:Node","info":{"props":{"reelbit.stream":"output","object.serial":900}}},
            {"id":51,"type":"PipeWire:Interface:Node","info":{"props":{"reelbit.stream":"input","object.serial":901}}},
            {"id":52,"type":"PipeWire:Interface:Node","info":{"props":{"node.name":"other","object.serial":902}}},
            {"id":60,"type":"PipeWire:Interface:Link","info":{"output-node-id":40,"input-node-id":50}},
            {"id":61,"type":"PipeWire:Interface:Link","info":{"output-node-id":41,"input-node-id":51}}
        ]);
        let config = json!({"levels":{"game":0.5,"mic":1.25}});
        let found = targets(dump.as_array().unwrap(), &config);
        assert_eq!(found, vec![(50, 900, 0.5), (51, 901, 1.25)]);
    }
    #[test]
    #[ignore = "requires isolated test nodes on PipeWire"]
    fn mix_probe() {
        let opts: Value = serde_json::from_str(&env::var("REELBIT_TEST_AUDIO").unwrap()).unwrap();
        let mut cmd = Command::new("true");
        let mut helpers = prepare(&mut cmd, &opts).unwrap();
        std::thread::sleep(Duration::from_secs(6));
        stop(&mut helpers);
    }
}
