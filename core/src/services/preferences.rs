use super::run;
use anyhow::{ensure, Context, Result};
use std::io::Write;
use std::{fs, path::Path};
use tauri::{image::Image, AppHandle};
use tempfile::NamedTempFile;

pub fn autostart(enabled: bool) -> Result<()> {
    let dir = dirs::config_dir()
        .context("No config directory")?
        .join("autostart");
    let path = dir.join("archdeck.desktop");
    if !enabled {
        if path.try_exists()? {
            fs::remove_file(path)?
        }
        return Ok(());
    }
    fs::create_dir_all(&dir)?;
    let mut temp = NamedTempFile::new_in(&dir)?;
    writeln!(temp,"[Desktop Entry]\nName=ArchDeck\nType=Application\nExec=archdeck --tray\nIcon=archdeck\nTerminal=false")?;
    temp.persist(path)?;
    Ok(())
}

pub fn tray_icon(app: &AppHandle, path: &str) -> Result<()> {
    let tray = app.tray_by_id("archdeck").context("No tray available")?;
    let default = app.default_window_icon().context("Missing ArchDeck icon")?;
    if path.is_empty() {
        tray.set_icon(Some(default.clone()))?
    } else {
        let file = Path::new(path);
        ensure!(
            file.is_file() && file.metadata()?.len() <= 2 * 1024 * 1024,
            "Select a PNG smaller than 2 MB"
        );
        let bytes = fs::read(file)?;
        check_png(&bytes)?;
        tray.set_icon(Some(Image::from_bytes(&bytes)?))?
    }
    Ok(())
}

pub const VERSION: &str = match option_env!("ARCHDECK_VERSION") {
    Some(version) => version,
    None => env!("CARGO_PKG_VERSION"),
};

pub fn release() -> Result<String> {
    let response = run(
        "curl",
        &[
            "-fsS",
            "--max-time",
            "15",
            "https://api.github.com/repos/sadid56/ArchDeck/releases/latest",
        ],
    )?;
    let value: serde_json::Value = serde_json::from_str(&response)?;
    let version = value["tag_name"]
        .as_str()
        .context("No release tag")?
        .trim_start_matches('v');
    ensure!(
        !version.is_empty() && version.bytes().all(|b| b.is_ascii_digit() || b == b'.'),
        "Unexpected release version"
    );
    Ok(version.into())
}

pub fn check_png(bytes: &[u8]) -> Result<()> {
    ensure!(
        bytes.starts_with(b"\x89PNG\r\n\x1a\n")
            && bytes.len() > 24
            && bytes[16..24]
                .chunks_exact(4)
                .all(|c| u32::from_be_bytes([c[0], c[1], c[2], c[3]]) <= 1024),
        "Choose a PNG up to 1024 × 1024"
    );
    Image::from_bytes(bytes)?;
    Ok(())
}
