//! Preferencias visuales. Del CSS solo leemos datos de la paleta.
use super::*;
use std::io::Read;
use std::sync::LazyLock;

pub const KEYS: [&str; 13] = [
    "bg", "sunk", "raised", "hover", "lift", "line", "text", "muted", "faint", "paper", "ink",
    "tally", "marker",
];
// Las tres primeras posiciones coinciden con las columnas de translations.json.
// La clave en español también es el texto de reserva si falta una traducción.
const LANGUAGES: [&str; 4] = ["en", "fr", "de", "es"];
pub static MESSAGES: LazyLock<Value> =
    LazyLock::new(|| serde_json::from_str(include_str!("translations.json")).unwrap());

pub fn translate(opts: &Value, message: &str) -> String {
    let lang = opts["appearance"]["language"].as_str().unwrap_or("es");
    LANGUAGES[..3]
        .iter()
        .position(|&s| s == lang)
        .and_then(|i| MESSAGES[message][i].as_str())
        .unwrap_or(message)
        .to_owned()
}

fn color(v: &str) -> bool {
    v.len() == 7 && v.starts_with('#') && v[1..].bytes().all(|b| b.is_ascii_hexdigit())
}

fn valid_palette(p: &Value) -> bool {
    p.as_object().is_some_and(|o| o.len() == KEYS.len() + 1)
        && KEYS.iter().all(|&k| p[k].as_str().is_some_and(color))
        && p["radius"].as_u64().is_some_and(|n| n <= 16)
}

pub fn migrate(opts: &mut Value) {
    if !opts["appearance"].is_object() {
        opts["appearance"] = json!({});
    }
    let a = &mut opts["appearance"];
    if !LANGUAGES.contains(&a["language"].as_str().unwrap_or("")) {
        a["language"] = json!("es");
    }
    if !valid_palette(&a["custom"]) {
        a["custom"] = Value::Null;
    }
    if !matches!(
        a["theme"].as_str(),
        Some("classic" | "day" | "ocean" | "plum")
    ) && !(a["theme"] == "custom" && !a["custom"].is_null())
    {
        a["theme"] = json!("classic");
    }
}

pub fn check(opts: &Value) -> Result<()> {
    let mut normalized = opts.clone();
    migrate(&mut normalized);
    if normalized["appearance"] != opts["appearance"] {
        return Err("Tema o idioma no válido.".into());
    }
    Ok(())
}

const BAD_CSS: &str =
    "CSS no válido. Usa :root con variables de Reelbit, colores #RRGGBB y un radio de 0 a 16 px.";

// Partimos del tema visible para que un CSS de una sola línea pueda cambiar
// únicamente el acento. Si falla una regla, descartamos la copia entera.
fn parse(css: &str, mut base: Value) -> Result<Value> {
    let mut plain = String::new();
    let mut rest = css;
    while let Some((before, comment)) = rest.split_once("/*") {
        plain.push_str(before);
        rest = comment.split_once("*/").ok_or(BAD_CSS)?.1;
    }
    plain.push_str(rest);
    let body = plain
        .trim()
        .strip_prefix(":root")
        .and_then(|s| s.trim().strip_prefix('{'))
        .and_then(|s| s.strip_suffix('}'))
        .ok_or(BAD_CSS)?;
    let mut found = false;
    for rule in body.split(';').map(str::trim).filter(|s| !s.is_empty()) {
        let (key, val) = rule.split_once(':').ok_or(BAD_CSS)?;
        let key = key.trim().strip_prefix("--").ok_or(BAD_CSS)?;
        let val = val.trim();
        if key == "radius" {
            let n = val
                .strip_suffix("px")
                .and_then(|s| s.parse::<u8>().ok())
                .filter(|&n| n <= 16)
                .ok_or(BAD_CSS)?;
            base[key] = json!(n);
        } else if KEYS.contains(&key) && color(val) {
            base[key] = json!(val.to_ascii_lowercase());
        } else {
            return Err(BAD_CSS.into());
        }
        found = true;
    }
    if !found || !valid_palette(&base) {
        return Err(BAD_CSS.into());
    }
    Ok(base)
}

fn css(p: &Value) -> Result<String> {
    if !valid_palette(p) {
        return Err(BAD_CSS.into());
    }
    let mut text = String::from("/* Reelbit */\n:root {\n");
    for key in KEYS {
        text.push_str(&format!("  --{key}: {};\n", p[key].as_str().unwrap()));
    }
    text.push_str(&format!("  --radius: {}px;\n}}\n", p["radius"]));
    Ok(text)
}

pub fn theme_file(data: &Value, write: bool) -> Result<Value> {
    let url = data["url"]
        .as_str()
        .and_then(|s| s.strip_prefix("file:///"))
        .ok_or("Elige un archivo CSS local.")?;
    let path = PathBuf::from("/").join(
        percent_encoding::percent_decode_str(url)
            .decode_utf8()
            .map_err(|_| "Elige un archivo CSS local.")?
            .as_ref(),
    );
    if !path
        .extension()
        .is_some_and(|s| s.eq_ignore_ascii_case("css"))
    {
        return Err("Elige un archivo CSS local.".into());
    }
    if write {
        let text = css(&data["palette"])?;
        let mut f = fs::File::create_new(&path).map_err(|e| match e.kind() {
            std::io::ErrorKind::AlreadyExists => {
                "El archivo ya existe. Elige otro nombre.".to_string()
            }
            _ => e.to_string(),
        })?;
        f.write_all(text.as_bytes()).map_err(|e| e.to_string())?;
        return Ok(Value::Null);
    }
    if !path.is_file() {
        return Err("Elige un archivo CSS local.".into());
    }
    let mut text = String::new();
    fs::File::open(path)
        .map_err(|e| e.to_string())?
        .take(65537)
        .read_to_string(&mut text)
        .map_err(|_| BAD_CSS)?;
    if text.len() > 65536 || !valid_palette(&data["palette"]) {
        return Err(BAD_CSS.into());
    }
    parse(&text, data["palette"].clone())
}

#[cfg(test)]
mod tests {
    use super::*;
    #[test]
    fn translation_columns_and_parameters() {
        for (original, row) in MESSAGES.as_object().unwrap() {
            let entries = row.as_array().unwrap();
            assert_eq!(entries.len(), 3, "{original}");
            for text in entries {
                let text = text.as_str().unwrap();
                assert!(!text.trim().is_empty());
                for arg in ["%1", "%2"] {
                    assert_eq!(
                        original.matches(arg).count(),
                        text.matches(arg).count(),
                        "{original}"
                    );
                }
            }
        }
    }
    fn palette() -> Value {
        let mut p = json!({"radius":8});
        for k in KEYS {
            p[k] = json!("#112233");
        }
        p
    }
    #[test]
    fn css_roundtrip_and_limits() {
        let example = parse(include_str!("../themes/Bosque.css"), json!({})).unwrap();
        assert_eq!(example["radius"], 6);
        assert!(valid_palette(&example));
        let p = palette();
        let other = parse(
            "/* test */ :root { --marker: #CC77ff; --radius: 0px }",
            p.clone(),
        )
        .unwrap();
        assert_eq!(other["marker"], "#cc77ff");
        assert_eq!(other["bg"], p["bg"]);
        assert_eq!(other["radius"], 0);
        assert_eq!(parse(&css(&other).unwrap(), p.clone()).unwrap(), other);
        for bad in [
            "",
            ":root{}",
            ":root{--bad: #112233}",
            ":root{--marker: url(file)}",
            ":root{--radius: 17px}",
            ":root{--bg: #112233} div{}",
            ":root{--bg: #gg0000}",
            "/*",
        ] {
            assert!(parse(bad, p.clone()).is_err());
        }
    }
    #[test]
    fn ui_changes_do_not_restart_capture() {
        let mut old = json!({});
        migrate(&mut old);
        assert_eq!(old["appearance"]["language"], "es");
        let mut new = old.clone();
        new["appearance"] = json!({"theme":"custom","language":"fr","custom":palette()});
        assert!(check(&new).is_ok());
        assert!(!restart_needed(&old, &new));
        assert_eq!(translate(&new, "Guardar"), "Enregistrer");
        new["appearance"]["language"] = json!("oops");
        new["appearance"]["custom"]["marker"] = json!("bad");
        assert!(check(&new).is_err());
        migrate(&mut new);
        assert_eq!(new, old);
    }
}
