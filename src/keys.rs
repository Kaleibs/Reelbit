//! En Wayland los atajos globales los recibe el compositor. Por eso generamos un archivo
//! Lua que Hyprland carga desde la configuración del usuario.
//!
//! Guardamos la combinación que entiende Hyprland por separado del texto que se ve en
//! pantalla. Traducir «Mayús» nunca debe cambiar la tecla que se dispara.
use super::*;
use std::process::Stdio;

/// Acción, argumento del ejecutable, tecla inicial y descripción para Hyprland.
const ACTIONS: [(&str, &str, &str, &str); 2] = [
    ("save", "--save", "F8", "guardar clip"),
    ("shot", "--shot", "F9", "capturar pantalla"),
];

pub fn migrate(opts: &mut Value) {
    if !opts["keys"].is_object() {
        opts["keys"] = json!({});
    }
    for (action, _, key, _) in ACTIONS {
        if !opts["keys"][action]["bind"].is_string() {
            opts["keys"][action] = json!({"bind": key, "label": key});
        }
    }
}

fn bind(keys: &Value, action: &str) -> Result<String> {
    let b = keys[action]["bind"]
        .as_str()
        .ok_or("Elige una tecla para cada atajo.")?
        .trim();
    let parts: Vec<&str> = b.split('+').map(str::trim).collect();
    let valid = !b.is_empty()
        && b.len() <= 64
        && b.chars()
            .all(|c| c.is_ascii_alphanumeric() || "_:+ ".contains(c))
        && parts.iter().all(|p| !p.is_empty());
    if !valid {
        return Err("Atajo de teclado no válido.".into());
    }
    Ok(parts.join(" + "))
}

pub fn check(keys: &Value) -> Result<()> {
    let save = bind(keys, "save")?;
    let shot = bind(keys, "shot")?;
    if save.eq_ignore_ascii_case(&shot) {
        return Err("Usa una tecla distinta para cada atajo.".into());
    }
    Ok(())
}

pub fn lua(keys: &Value) -> Result<String> {
    check(keys)?;
    let mut text = String::from(
        "-- Generado por Reelbit. Cambia estas teclas en Reelbit > Ajustes > Atajos.\n",
    );
    for (action, flag, _, what) in ACTIONS {
        text += &format!(
            "hl.bind(\"{}\", hl.dsp.exec_cmd(\"~/.local/bin/reelbit {flag}\"), {{ description = \"Reelbit: {what}\" }})\n",
            bind(keys, action)?
        );
    }
    Ok(text)
}

pub fn file() -> PathBuf {
    config().with_file_name("hyprland.lua")
}

/// Evita recargar todo Hyprland cada vez que se abre la galería.
pub fn apply(keys: &Value) -> Result<()> {
    if desktop::current() != desktop::Session::Hyprland {
        return Ok(());
    }
    let text = lua(keys)?;
    if fs::read_to_string(file()).is_ok_and(|old| old == text) {
        return Ok(());
    }
    fs::create_dir_all(config().parent().unwrap()).map_err(|e| e.to_string())?;
    let temp = file().with_extension(format!("{}.new", std::process::id()));
    fs::write(&temp, &text)
        .and_then(|_| fs::rename(&temp, file()))
        .map_err(|e| e.to_string())?;
    let _ = Command::new("hyprctl")
        .arg("reload")
        .stdout(Stdio::null())
        .stderr(Stdio::null())
        .status();
    Ok(())
}

#[cfg(test)]
mod tests {
    use super::*;
    #[test]
    fn defaults_and_any_key() {
        let mut opts = json!({});
        migrate(&mut opts);
        assert_eq!(opts["keys"]["save"]["bind"], "F8");
        opts["keys"]["shot"] =
            json!({"bind":"SUPER+SHIFT + code:191","label":"Super Mayús Tecla 191"});
        let text = lua(&opts["keys"]).unwrap();
        assert!(text.contains("hl.bind(\"F8\", hl.dsp.exec_cmd(\"~/.local/bin/reelbit --save\")"));
        assert!(text.contains("hl.bind(\"SUPER + SHIFT + code:191\""));
        opts["keys"]["shot"]["bind"] = json!("mouse:275");
        assert!(check(&opts["keys"]).is_ok());
    }
    #[test]
    fn rejects_unsafe_or_repeated_keys() {
        for bad in ["F8\") os.execute(\"x", "", "SUPER + ", "a\nb"] {
            let keys = json!({"save":{"bind":bad},"shot":{"bind":"F9"}});
            assert!(lua(&keys).is_err(), "{bad}");
        }
        let same = json!({"save":{"bind":"f8"},"shot":{"bind":"F8"}});
        assert!(check(&same).is_err());
    }
}
