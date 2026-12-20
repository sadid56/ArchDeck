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

pub fn default_tray_icon() -> Result<Image<'static>> {
    Image::from_bytes(include_bytes!("../../icons/tray.png")).context("Invalid default tray icon")
}

pub fn preset_tray_icon(name: &str) -> Option<Result<Image<'static>>> {
    let bytes: &[u8] = match name {
        "bot" => include_bytes!("../../icons/tray-bot.png"),
        "gear" => include_bytes!("../../icons/tray-gear.png"),
        "cat" => include_bytes!("../../icons/tray-cat.png"),
        "shield" => include_bytes!("../../icons/tray-shield.png"),
        "box" => include_bytes!("../../icons/tray-box.png"),
        _ => return None,
    };
    Some(Image::from_bytes(bytes).context("Invalid preset tray icon"))
}

pub fn tray_icon(app: &AppHandle, path: &str) -> Result<()> {
    let tray = app.tray_by_id("archdeck").context("No tray available")?;
    if path.is_empty() {
        tray.set_icon(Some(default_tray_icon()?))?
    } else if let Some(preset) = path.strip_prefix("preset:") {
        let icon = preset_tray_icon(preset).context("Unknown preset tray icon")??;
        tray.set_icon(Some(icon))?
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

fn validate_release_version(raw: &str) -> Result<String> {
    let version = raw.trim().trim_start_matches('v');
    ensure!(
        !version.is_empty() && version.bytes().all(|b| b.is_ascii_digit() || b == b'.'),
        "Unexpected release version"
    );
    Ok(version.into())
}

fn parse_release_redirect(url: &str) -> Result<String> {
    let tag = url
        .trim()
        .rsplit_once("/releases/tag/")
        .map(|(_, t)| t.split(['?', '#']).next().unwrap_or(t))
        .context("No release tag in redirect URL")?;
    validate_release_version(tag)
}

pub fn release() -> Result<String> {
    let ua = format!("ArchDeck/{VERSION}");
    let api_result = run(
        "curl",
        &[
            "-fsS",
            "--max-time",
            "15",
            "-H",
            "Accept: application/vnd.github+json",
            "-H",
            &format!("User-Agent: {ua}"),
            "https://api.github.com/repos/sadid56/ArchDeck/releases/latest",
        ],
    );
    if let Ok(response) = api_result {
        let value: serde_json::Value = serde_json::from_str(&response)?;
        let tag = value["tag_name"].as_str().context("No release tag")?;
        return validate_release_version(tag);
    }

    // Fallback avoids GitHub REST API unauthenticated rate limits (HTTP 403).
    let effective_url = run(
        "curl",
        &[
            "-fsSL",
            "--max-time",
            "15",
            "-o",
            "/dev/null",
            "-w",
            "%{url_effective}",
            "https://github.com/sadid56/ArchDeck/releases/latest",
        ],
    )?;
    parse_release_redirect(&effective_url)
}

pub fn check_png(bytes: &[u8]) -> Result<()> {
    ensure!(
        bytes.starts_with(b"\x89PNG\r\n\x1a\n")
            && bytes.len() > 24
            && bytes[16..24]
                .as_chunks::<4>()
                .0
                .iter()
                .all(|c| u32::from_be_bytes(*c) <= 1024),
        "Choose a PNG up to 1024 × 1024"
    );
    Image::from_bytes(bytes)?;
    Ok(())
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn parses_release_redirect_and_rejects_bad_tags() {
        assert_eq!(
            parse_release_redirect("https://github.com/sadid56/ArchDeck/releases/tag/v2.0.3")
                .unwrap(),
            "2.0.3"
        );
        assert_eq!(
            parse_release_redirect("https://github.com/sadid56/ArchDeck/releases/tag/2.1.0?tab=1")
                .unwrap(),
            "2.1.0"
        );
        assert!(
            parse_release_redirect("https://github.com/sadid56/ArchDeck/releases/latest").is_err()
        );
        assert!(validate_release_version("v2.0.0-rc1").is_err());
    }
}
