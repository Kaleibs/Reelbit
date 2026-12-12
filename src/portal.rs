//! El selector del escritorio responde por una señal de D-Bus. Nos suscribimos
//! antes de llamar al portal para no perder la respuesta de un selector rápido.
use super::*;
use dbus::{arg::PropMap, blocking::Connection, message::MatchRule};
use std::{sync::mpsc, time::Instant};

const BUS: &str = "org.freedesktop.portal.Desktop";
const ROOT: &str = "/org/freedesktop/portal/desktop";
const FAILED: &str = "No se pudo capturar la pantalla.";

fn local_path(uri: &str) -> Option<PathBuf> {
    use std::os::unix::ffi::OsStringExt;
    let path = uri.strip_prefix("file://")?;
    if !path.starts_with('/') {
        return None;
    }
    Some(std::ffi::OsString::from_vec(percent_encoding::percent_decode_str(path).collect()).into())
}

pub fn screenshot(part: &Path) -> Result<()> {
    let unavailable = "Comprueba el portal de capturas de tu escritorio.";
    let bus = Connection::new_session().map_err(|_| unavailable)?;
    let rule = MatchRule::new_signal("org.freedesktop.portal.Request", "Response").with_sender(BUS);
    let (tx, rx) = mpsc::channel();
    bus.add_match(rule, move |(status, data): (u32, PropMap), _, msg| {
        if let Some(path) = msg.path() {
            let uri = data
                .get("uri")
                .and_then(|v| v.0.as_str())
                .map(str::to_owned);
            let _ = tx.send((path.to_string(), status, uri));
        }
        true
    })
    .map_err(|_| unavailable)?;
    let proxy = bus.with_proxy(BUS, ROOT, Duration::from_secs(10));
    let (handle,): (dbus::Path<'static>,) = proxy
        .method_call(
            "org.freedesktop.portal.Screenshot",
            "Screenshot",
            ("", PropMap::new()),
        )
        .map_err(|_| unavailable)?;
    let deadline = Instant::now() + Duration::from_secs(120);
    loop {
        while let Ok((path, status, uri)) = rx.try_recv() {
            if path != *handle {
                continue;
            }
            if status == 1 {
                return Err("Captura cancelada o no disponible.".into());
            }
            if status != 0 {
                return Err(FAILED.into());
            }
            let src = uri.as_deref().and_then(local_path).ok_or(FAILED)?;
            // El archivo original pertenece al portal y puede estar en Documentos.
            fs::copy(src, part).map_err(|_| FAILED)?;
            return Ok(());
        }
        let remaining = deadline
            .checked_duration_since(Instant::now())
            .ok_or(FAILED)?;
        bus.process(remaining).map_err(|_| unavailable)?;
    }
}

#[test]
fn only_local_screenshots() {
    assert_eq!(
        local_path("file:///tmp/una%20foto.png"),
        Some(PathBuf::from("/tmp/una foto.png"))
    );
    assert_eq!(local_path("file://remote/tmp/a"), None);
    assert_eq!(local_path("https://example.org/a"), None);
}
