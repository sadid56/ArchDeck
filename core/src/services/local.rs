use super::run;
use crate::models::Package;
use anyhow::{ensure, Context, Result};
use std::{
    fs,
    io::{Read, Write},
    os::unix::fs::PermissionsExt,
    path::{Path, PathBuf},
};
use tempfile::NamedTempFile;
use walkdir::WalkDir;

fn home() -> Result<PathBuf> {
    dirs::home_dir().context("No home directory")
}
fn root() -> Result<PathBuf> {
    Ok(home()?.join(".local/opt/archdeck"))
}
fn apps() -> Result<PathBuf> {
    Ok(home()?.join("Applications"))
}
fn text(path: &Path) -> Result<&str> {
    path.to_str().context("Expected a UTF-8 path")
}
fn filename(path: &Path) -> Result<&str> {
    let s = path
        .file_name()
        .and_then(|s| s.to_str())
        .context("Missing filename")?;
    ensure!(!s.chars().any(char::is_control), "Invalid filename");
    Ok(s)
}
fn image(name: &str) -> bool {
    name.to_ascii_lowercase().ends_with(".appimage")
}
fn launcher(kind: &str, id: &str) -> Result<PathBuf> {
    let folder = dirs::data_dir()
        .context("Missing data folder")?
        .join("applications");
    fs::create_dir_all(&folder)?;
    Ok(folder.join(format!("archdeck-{kind}-{id}.desktop")))
}
// Read the embedded filesystem as data. Never launch a downloaded AppImage to inspect it.
fn extract_icon(path: &Path, stem: &str) -> Result<String> {
    let mut prefix = Vec::new();
    fs::File::open(path)?
        .take(8 * 1024 * 1024)
        .read_to_end(&mut prefix)?;
    ensure!(
        prefix.starts_with(b"\x7fELF") && prefix.get(8..11) == Some(b"AI\x02"),
        "Not a type 2 image"
    );
    let offset = prefix
        .windows(32)
        .position(|s| s.starts_with(b"hsqs") && s[28..32] == [4, 0, 0, 0])
        .context("Missing SquashFS")?;
    let dir = dirs::data_dir()
        .context("Missing data directory")?
        .join("icons");
    fs::create_dir_all(&dir)?;
    let tmp = NamedTempFile::new_in(&dir)?;
    let status = std::process::Command::new("/usr/bin/timeout")
        .args([
            "-k",
            "1",
            "5",
            "/usr/bin/prlimit",
            "--fsize=2097152",
            "--",
            "/usr/bin/sqfscat",
            "-p",
            "1",
            "-mem",
            "16M",
            "-o",
            &offset.to_string(),
            text(path)?,
            ".DirIcon",
        ])
        .stdout(tmp.as_file().try_clone()?)
        .stderr(std::process::Stdio::null())
        .status()?;
    ensure!(status.success(), "Icon extraction failed");
    let bytes = fs::read(tmp.path())?;
    super::preferences::check_png(&bytes)?;
    let id = format!("archdeck-appimage-{stem}");
    tmp.persist(dir.join(format!("{id}.png")))?;
    Ok(id.replace('\\', "\\\\"))
}
fn write_launcher(dest: &Path, name: &str, exe: &Path, icon: &str) -> Result<()> {
    let path = text(exe)?;
    ensure!(
        !path.chars().any(char::is_control),
        "Invalid executable path"
    );
    let escaped = path
        .replace('\\', "\\\\\\\\")
        .replace('%', "%%")
        .replace('"', "\\\\\"")
        .replace('$', "\\\\$")
        .replace('`', "\\\\`");
    let mut tmp = NamedTempFile::new_in(dest.parent().context("Missing launcher directory")?)?;
    writeln!(tmp,"[Desktop Entry]\nType=Application\nName={}\nExec=\"{}\"\nIcon={icon}\nTerminal=false\nCategories=Utility;",name.replace('\\',"\\\\"),escaped)?;
    tmp.persist(dest)?;
    Ok(())
}
fn image_record(id: &str) -> Result<PathBuf> {
    Ok(dirs::data_local_dir()
        .context("Missing data directory")?
        .join("archdeck/images")
        .join(id))
}
fn identity(path: &Path) -> Result<String> {
    use std::os::unix::fs::MetadataExt;
    let m = path.symlink_metadata()?;
    ensure!(m.is_file(), "Expected regular AppImage");
    Ok(format!(
        "{}:{}:{}:{}:{}",
        m.dev(),
        m.ino(),
        m.size(),
        m.mtime(),
        m.mtime_nsec()
    ))
}
fn managed(path: &Path) -> Result<bool> {
    let record = image_record(filename(path)?)?;
    Ok(fs::read_to_string(record).ok().as_ref() == Some(&identity(path)?))
}
pub fn installed() -> Result<Vec<Package>> {
    let mut rows = vec![];
    for dir in [apps()?, root()?] {
        if !dir.try_exists()? {
            continue;
        }
        for file in fs::read_dir(&dir)? {
            let file = file?;
            let path = file.path();
            let Ok(id) = filename(&path) else { continue };
            let mut p = if dir == apps()? && file.file_type()?.is_file() && image(id) {
                let mut image = Package::new("AppImage", id, "");
                if !managed(&path)? {
                    image.scope = "External".into();
                }
                image
            } else if dir == root()?
                && file.file_type()?.is_dir()
                && !id.starts_with('.')
                && path.join("archive-name").is_file()
            {
                let mut row = Package::new("Archive", id, "");
                row.name = fs::read_to_string(path.join("archive-name"))?;
                row
            } else {
                continue;
            };
            p.installed = true;
            p.description = text(&path)?.into();
            rows.push(p);
        }
    }
    Ok(rows)
}
pub fn remove(p: &Package) -> Result<String> {
    ensure!(
        installed()?
            .iter()
            .any(|x| x.source == p.source && x.id == p.id),
        "Unknown local installation"
    );
    let id = Path::new(&p.id);
    let desktop = if p.source == "AppImage" {
        let path = apps()?.join(id);
        ensure!(
            managed(&path)?,
            "Refusing to remove an external or replaced AppImage"
        );
        fs::remove_file(path)?;
        fs::remove_file(image_record(&p.id)?)?;
        if let (Some(data), Some(stem)) =
            (dirs::data_dir(), id.file_stem().and_then(|s| s.to_str()))
        {
            for ext in ["png", "svg"] {
                let icon = data
                    .join("icons")
                    .join(format!("archdeck-appimage-{stem}.{ext}"));
                if icon.try_exists()? {
                    fs::remove_file(icon)
                        .context("AppImage removed but cached icon cleanup failed")?
                }
            }
        }
        launcher(
            "appimage",
            text(Path::new(id.file_stem().context("Missing name")?))?,
        )?
    } else {
        fs::remove_dir_all(root()?.join(id))?;
        launcher("tarball", &p.id)?
    };
    if desktop.try_exists()? {
        fs::remove_file(desktop).context("Removed installation but launcher cleanup failed")?
    }
    Ok(format!("Removed {}", p.name))
}

fn entry_point(dir: &Path) -> Option<PathBuf> {
    let mut executables = Vec::new();
    let mut desktop_entries = vec![];
    for entry in WalkDir::new(dir).follow_links(false).into_iter().flatten() {
        if entry.file_type().is_file()
            && entry.path().extension().is_some_and(|ext| ext == "desktop")
            && entry.metadata().ok()?.len() < 65536
        {
            if let Ok(data) = fs::read_to_string(entry.path()) {
                if let Some(bin) = data
                    .lines()
                    .find_map(|s| s.strip_prefix("Exec="))
                    .and_then(|s| s.split_whitespace().next())
                {
                    desktop_entries.push(bin.trim_matches('"').to_string());
                }
            }
        }
        if entry.file_name().to_string_lossy().starts_with("._") {
            continue;
        }
        if entry.file_type().is_file() && entry.metadata().ok()?.permissions().mode() & 0o111 != 0 {
            executables.push(entry.into_path())
        }
    }
    if executables.len() == 1 {
        return executables.pop();
    }
    let mut runs = executables.iter().filter(|p| p.ends_with("AppRun"));
    if let Some(first) = runs.next() {
        return runs.next().is_none().then(|| first.clone());
    }
    let mut matches = executables.into_iter().filter(|path| {
        desktop_entries
            .iter()
            .any(|name| Path::new(name).file_name() == path.file_name())
    });
    let first = matches.next()?;
    matches.next().is_none().then_some(first)
}
pub fn install(path: &Path) -> Result<String> {
    ensure!(path.is_absolute() && path.is_file(), "Select a local file");
    let name = filename(path)?;
    if image(name) {
        let folder = apps()?;
        fs::create_dir_all(&folder)?;
        let dest = folder.join(name);
        let existing = dest.symlink_metadata().is_ok();
        ensure!(
            !existing || managed(&dest)?,
            "An unmanaged file already exists. Choose another filename."
        );
        #[cfg(target_os = "linux")]
        super::safety::space(&folder, path.metadata()?.len().saturating_add(512 << 20))?;
        let stem = path
            .file_stem()
            .and_then(|s| s.to_str())
            .context("Invalid AppImage")?;
        let mut tmp = NamedTempFile::new_in(&folder)?;
        std::io::copy(&mut fs::File::open(path)?, &mut tmp)?;
        tmp.as_file()
            .set_permissions(fs::Permissions::from_mode(0o755))?;
        let marker = image_record(name)?;
        fs::create_dir_all(marker.parent().context("Missing record directory")?)?;
        if existing {
            ensure!(managed(&dest)?, "AppImage changed");
            tmp.persist(&dest)?;
        } else {
            tmp.persist_noclobber(&dest)?;
        }
        let mut meta = NamedTempFile::new_in(marker.parent().context("Missing record directory")?)?;
        write!(meta, "{}", identity(&dest)?)?;
        meta.persist(marker)?;
        let icon = extract_icon(&dest, stem).unwrap_or_else(|_| "application-x-executable".into());
        write_launcher(&launcher("appimage", stem)?, stem, &dest, &icon)
            .context("Installed AppImage but could not create launcher")?;
        return Ok(format!("Installed {}", dest.display()));
    }
    ensure!(
        [".tgz", ".tar.gz", ".tar.xz", ".tar.zst", ".tar.bz2"]
            .iter()
            .any(|s| name.ends_with(s)),
        "Unsupported archive"
    );
    let root = root()?;
    fs::create_dir_all(&root)?;
    let stage = tempfile::Builder::new()
        .prefix(".stage-")
        .tempdir_in(&root)?;
    let files = stage.path().join("files");
    fs::create_dir(&files)?;
    run(
        "python3",
        &[
            "-ISc",
            include_str!("helpers/extract.py"),
            text(path)?,
            text(&files)?,
        ],
    )?;
    fs::write(stage.path().join("archive-name"), name)?;
    let id = filename(stage.path())?.trim_start_matches(".stage-");
    let dest = root.join(id);
    ensure!(!dest.try_exists()?, "Archive ID collision");
    fs::rename(stage.path(), &dest)?;
    if let Some(exe) = entry_point(&dest.join("files")) {
        write_launcher(
            &launcher("tarball", id)?,
            name,
            &exe,
            "application-x-executable",
        )
        .context("Extracted archive but launcher creation failed")?;
        Ok(format!("Installed {name}"))
    } else {
        Ok(format!(
            "Extracted to {}. No unique launcher found.",
            dest.display()
        ))
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    #[test]
    fn ambiguous_archive() {
        let dir = tempfile::tempdir().unwrap();
        for name in ["first", "second", "AppRun"] {
            let path = dir.path().join(name);
            fs::write(&path, "").unwrap();
            fs::set_permissions(&path, fs::Permissions::from_mode(0o755)).unwrap();
            if name == "second" {
                assert!(entry_point(dir.path()).is_none())
            }
        }
        assert_eq!(entry_point(dir.path()).unwrap(), dir.path().join("AppRun"));
    }
}

#[cfg(test)]
mod isolated_tests {
    use super::*;
    #[test]
    fn local_installation_lifecycle() -> Result<()> {
        // The child process gets an isolated HOME without mutating other tests' environment.
        if std::env::var_os("ARCHDECK_TEST_CHILD").is_none() {
            let tmp = tempfile::tempdir()?;
            let status = std::process::Command::new(std::env::current_exe()?)
                .args([
                    "--exact",
                    "services::local::isolated_tests::local_installation_lifecycle",
                ])
                .env("HOME", tmp.path())
                .env("XDG_DATA_HOME", tmp.path().join("data"))
                .env("ARCHDECK_TEST_CHILD", "1")
                .status()?;
            ensure!(status.success(), "Local installation test failed");
            return Ok(());
        }
        let src = home()?.join("My Editor.AppImage");
        fs::write(&src, "first")?;
        install(&src)?;
        let dest = apps()?.join("My Editor.AppImage");
        install(&dest)?;
        assert_eq!(fs::read(&dest)?, b"first");
        fs::write(&src, "second")?;
        install(&src)?;
        assert_eq!(fs::read(&dest)?, b"second");
        let link = launcher("appimage", "My Editor")?;
        assert!(link.is_file());
        assert!(remove(&Package::new("AppImage", "../My Editor.AppImage", "")).is_err());
        remove(&installed()?[0])?;
        assert!(!link.exists() && !dest.exists() && src.is_file());
        fs::write(&dest, "external")?;
        let external = installed()?.remove(0);
        assert_eq!(external.scope, "External");
        assert!(remove(&external).is_err());
        assert!(install(&src).is_err());
        assert_eq!(fs::read(&dest)?, b"external");
        fs::remove_file(&dest)?;
        if Path::new("/usr/bin/bsdtar").exists() && Path::new("/usr/bin/timeout").exists() {
            let archive = home()?.join("Demo.tar.gz");
            fs::set_permissions(&src, fs::Permissions::from_mode(0o755))?;
            run(
                "bsdtar",
                &[
                    "-czf",
                    text(&archive)?,
                    "-C",
                    text(&home()?)?,
                    filename(&src)?,
                ],
            )?;
            install(&archive)?;
            let row = installed()?.remove(0);
            let link = launcher("tarball", &row.id)?;
            assert!(link.is_file());
            remove(&row)?;
            assert!(!link.exists());
            fs::write(&archive, "not an archive")?;
            assert!(install(&archive).is_err());
            assert!(installed()?.is_empty())
        }
        Ok(())
    }
}
