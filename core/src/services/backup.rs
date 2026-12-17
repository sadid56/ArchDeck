use super::{run, validate};
use anyhow::{ensure, Context, Result};
use serde::Serialize;
use std::{collections::BTreeSet, fs, io::Write, path::PathBuf, time::UNIX_EPOCH};

#[derive(Serialize)]
pub struct Backup {
    path: String,
    created: u64,
    packages: usize,
    missing: Vec<String>,
}

fn path() -> Result<PathBuf> {
    Ok(dirs::data_dir()
        .context("No data directory")?
        .join("archdeck/explicit-packages.txt"))
}

fn names(text: &str) -> Result<BTreeSet<&str>> {
    let mut set = BTreeSet::new();
    for name in text.lines() {
        validate(name)?;
        ensure!(
            !name.contains(['/', ':', '@']) && name.len() <= 255,
            "Invalid repository package name"
        );
        set.insert(name);
    }
    ensure!(!set.is_empty(), "Empty package inventory");
    Ok(set)
}

fn installed() -> Result<String> {
    run("pacman", &["-Qq"])
}
pub fn inventory() -> Result<Option<Backup>> {
    let file = path()?;
    if !file.try_exists()? {
        return Ok(None);
    }
    let meta = file.symlink_metadata()?;
    ensure!(
        meta.is_file() && meta.len() < 4 * 1024 * 1024,
        "Unexpected package list file"
    );
    let text = fs::read_to_string(&file)?;
    let saved = names(&text)?;
    let current = installed()?;
    let local = names(&current)?;
    Ok(Some(Backup {
        path: file.display().to_string(),
        created: meta.modified()?.duration_since(UNIX_EPOCH)?.as_secs(),
        packages: saved.len(),
        missing: saved.difference(&local).map(|s| s.to_string()).collect(),
    }))
}
pub fn save() -> Result<String> {
    let list = run("pacman", &["-Qqen"])?;
    let count = names(&list)?.len();
    let file = path()?;
    let dir = file.parent().context("Invalid package list path")?;
    fs::create_dir_all(dir)?;
    let mut temp = tempfile::NamedTempFile::new_in(dir)?;
    temp.write_all(list.as_bytes())?;
    temp.persist(file)?;
    Ok(format!(
        "Saved {count} explicitly installed repository packages"
    ))
}

pub fn restore(preview: &str) -> Result<Vec<String>> {
    let backup = inventory()?.context("Create an inventory first")?;
    ensure!(
        !backup.missing.is_empty() && backup.missing.join("\n") == preview,
        "Package list changed. Refresh and review again."
    );
    let repos = run("pacman", &["-Slq"])?;
    let available = names(&repos)?;
    let mut args = vec![
        "sudo".into(),
        "/usr/bin/pacman".into(),
        "-S".into(),
        "--needed".into(),
        "--".into(),
    ];
    for name in backup.missing {
        ensure!(
            available.contains(name.as_str()),
            "{name} is no longer in the configured repositories. Review it manually."
        );
        args.push(name);
    }
    Ok(args)
}

#[cfg(test)]
mod tests {
    use super::*;
    #[test]
    fn strict_inventory() {
        for s in ["", "-S", "--noconfirm", "x/y", "a=2", "a b", "./file"] {
            assert!(names(s).is_err())
        }
        assert_eq!(names("linux\nlinux\nlibc++").unwrap().len(), 2);
    }
}
