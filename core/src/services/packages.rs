use super::{read, run, validate};
use crate::models::{Package, Request};
use anyhow::{bail, ensure, Context, Result};
use serde::Deserialize;
use std::collections::HashMap;

fn local_versions() -> Result<HashMap<String, String>> {
    run("pacman", &["-Q"])?
        .lines()
        .map(|line| {
            let (name, version) = line.split_once(' ').context("Malformed pacman -Q record")?;
            Ok((name.into(), version.into()))
        })
        .collect()
}

fn catalog(output: &str, local: &HashMap<String, String>) -> Result<Vec<Package>> {
    let mut rows: Vec<Package> = vec![];
    for line in output.lines().filter(|s| !s.trim().is_empty()) {
        if line.starts_with(char::is_whitespace) {
            let p = rows.last_mut().context("Description without package")?;
            if !p.description.is_empty() {
                p.description.push(' ')
            }
            p.description.push_str(line.trim());
            continue;
        }
        let mut fields = line.split_whitespace();
        let (repo, id) = fields
            .next()
            .and_then(|s| s.split_once('/'))
            .context("Malformed pacman repository entry")?;
        let mut p = Package::new("Pacman", id, fields.next().context("Missing version")?);
        p.repo = repo.into();
        p.installed = local.contains_key(id);
        rows.push(p)
    }
    Ok(rows)
}
fn repositories() -> Result<Vec<Package>> {
    catalog(
        &run("pacman", &["-Ss", "--color", "never"])?,
        &local_versions()?,
    )
}

fn inventory(identify: bool) -> Result<Vec<Package>> {
    let mut packages = local_versions()?;
    let mut rows = vec![];
    for line in run("pacman", &["-Sl"])?.lines() {
        let mut fields = line.split_whitespace();
        if let (Some(repo), Some(id)) = (fields.next(), fields.next()) {
            if let Some(version) = packages.remove(id) {
                let mut p = Package::new("Pacman", id, &version);
                p.repo = repo.into();
                rows.push(p)
            }
        }
    }
    let mut aur_packages = HashMap::new();
    if identify {
        let foreign: Vec<_> = packages.keys().collect();
        for batch in foreign.chunks(80) {
            let params = batch
                .iter()
                .map(|id| format!("arg[]={id}"))
                .collect::<Vec<_>>();
            let mut args = vec![
                "-fsS",
                "--max-time",
                "15",
                "-G",
                "https://aur.archlinux.org/rpc/",
                "--data",
                "v=5&type=info",
            ];
            for param in &params {
                args.extend(["--data-urlencode", param.as_str()])
            }
            let response: AurResult = serde_json::from_str(&run("curl", &args)?)?;
            if let Some(message) = response.error {
                bail!("{message}")
            }
            for item in response.results {
                aur_packages.insert(item.name.clone(), item);
            }
        }
    }
    for (id, version) in packages {
        let mut p = Package::new("Pacman", &id, &version);
        if let Some(entry) = aur_packages.remove(&id) {
            p.source = "AUR".into();
            p.description = entry.flags();
            p.repo = entry.package_base
        } else {
            p.repo = "Foreign".into();
        }
        rows.push(p);
    }
    for p in &mut rows {
        p.installed = true;
    }
    rows.sort_by(|a, b| a.id.cmp(&b.id));
    Ok(rows)
}

#[derive(Deserialize)]
struct AurResult {
    results: Vec<AurEntry>,
    error: Option<String>,
}
#[derive(Deserialize)]
#[serde(rename_all = "PascalCase")]
struct AurEntry {
    name: String,
    version: String,
    description: Option<String>,
    package_base: String,
    maintainer: Option<String>,
    out_of_date: Option<i64>,
}
impl AurEntry {
    fn flags(&self) -> String {
        let mut flags = vec![];
        if self.maintainer.is_none() {
            flags.push("No AUR maintainer")
        }
        if self.out_of_date.is_some() {
            flags.push("Flagged out of date")
        }
        flags.join(" · ")
    }
}

fn aur(query: &str) -> Result<Vec<Package>> {
    ensure!(
        (2..=128).contains(&query.chars().count()),
        "Enter 2–128 characters"
    );
    let data = run(
        "curl",
        &[
            "-fsS",
            "--max-time",
            "20",
            "-G",
            "https://aur.archlinux.org/rpc/",
            "--data",
            "v=5&type=search&by=name-desc",
            "--data-urlencode",
            &format!("arg={query}"),
        ],
    )?;
    let result: AurResult = serde_json::from_str(&data)?;
    if let Some(error) = result.error {
        bail!("{error}")
    }
    let local = local_versions()?;
    Ok(result
        .results
        .into_iter()
        .map(|entry| {
            let mut p = Package::new("AUR", &entry.name, &entry.version);
            p.repo = entry.package_base;
            p.description = entry.description.unwrap_or_default();
            p.installed = local.contains_key(&entry.name);
            p
        })
        .collect())
}

fn flatpak(r: &Request) -> Result<Vec<Package>> {
    let mut rows = vec![];
    for scope in ["user", "system"] {
        let flag = format!("--{scope}");
        let action = if r.action == "installed" {
            "list"
        } else {
            "remote-ls"
        };
        let installed = if r.action == "explore" {
            run("flatpak", &["list", &flag, "--app", "--columns=ref"])?
        } else {
            String::new()
        };
        let refs = installed.lines().collect::<std::collections::HashSet<_>>();
        let mut args = vec![
            action,
            &flag,
            "--columns=ref,name,version,origin,description",
        ];
        if r.action == "updates" {
            args.push("--updates")
        } else {
            args.push("--app")
        }
        for line in run("flatpak", &args)?.lines() {
            let mut cols = line.split('\t');
            let id = cols.next().context("Missing Flatpak ref")?;
            let name = cols.next().context("Missing Flatpak name")?;
            let mut p = Package::new("Flatpak", id, cols.next().unwrap_or_default());
            p.scope = scope.into();
            p.repo = cols.next().unwrap_or_default().into();
            p.description = cols.next().unwrap_or_default().into();
            if !name.is_empty() {
                p.name = name.into()
            }
            p.installed = r.action != "explore" || refs.contains(id);
            rows.push(p);
        }
    }
    Ok(rows)
}

pub fn helper(name: &str) -> Result<&'static str> {
    match name {
        "yay" => Ok("yay"),
        "paru" => Ok("paru"),
        _ => bail!("Choose yay or paru"),
    }
}

fn updates(source: &str, data: &str) -> Result<Vec<Package>> {
    data.lines()
        .filter(|s| !s.trim().is_empty())
        .map(|line| {
            let (id, version) = line.split_once(' ').context("Unexpected update format")?;
            validate(id)?;
            ensure!(version.contains(" -> "), "Unexpected update record: {line}");
            let mut p = Package::new(source, id, version);
            p.installed = true;
            Ok(p)
        })
        .collect()
}

pub fn pacman_updates() -> Result<Vec<Package>> {
    // Manual and scheduled calls share checkupdates' temporary Pacman database.
    static CHECK: std::sync::Mutex<()> = std::sync::Mutex::new(());
    let _guard = CHECK.lock().unwrap_or_else(|err| err.into_inner());
    updates("Pacman", &read("checkupdates", &["--nocolor"], &[2])?)
}

fn firmware() -> Result<Vec<Package>> {
    let data = read("fwupdmgr", &["get-updates", "--json"], &[2])?;
    if data.is_empty() {
        return Ok(vec![]);
    }
    let root: serde_json::Value = serde_json::from_str(&data)?;
    let mut rows = vec![];
    for device in root["Devices"]
        .as_array()
        .context("Invalid firmware response")?
    {
        let release = &device["Releases"][0];
        if release.is_null() {
            continue;
        }
        let mut p = Package::new(
            "Firmware",
            device["DeviceId"].as_str().context("Missing device ID")?,
            &format!(
                "{} → {}",
                device["Version"].as_str().unwrap_or("?"),
                release["Version"].as_str().unwrap_or("?")
            ),
        );
        p.name = device["Name"].as_str().unwrap_or(&p.id).into();
        p.description = release["Summary"].as_str().unwrap_or_default().into();
        rows.push(p);
    }
    Ok(rows)
}

pub fn list(r: Request) -> Result<Vec<Package>> {
    let source = r.package.source.as_str();
    match (r.action.as_str(), source) {
        ("installed", "Pacman") => inventory(false),
        ("installed", "Identified") => inventory(true),
        ("explore", "Pacman") => repositories(),
        ("explore", "AUR") => aur(&r.query),
        ("installed" | "explore" | "updates", "Flatpak") => flatpak(&r),
        ("updates", "Pacman") => pacman_updates(),
        ("updates", "AUR") => updates(
            source,
            &read(helper(&r.helper)?, &["-Qua", "--color", "never"], &[1])?,
        ),
        ("updates", "Firmware") => firmware(),
        ("installed", "Local") => super::local::installed(),
        _ => bail!("Unsupported package provider"),
    }
}

pub fn details(p: Package) -> Result<String> {
    if matches!(p.source.as_str(), "Archive" | "AppImage") {
        return Ok(p.description);
    }
    validate(&p.id)?;
    let id = p.id.as_str();
    match p.source.as_str() {
        "AUR" if !p.repo.is_empty() => {
            validate(&p.repo)?;
            run(
                "curl",
                &[
                    "-fsS",
                    "--max-time",
                    "20",
                    &format!(
                        "https://aur.archlinux.org/cgit/aur.git/plain/PKGBUILD?h={}",
                        p.repo
                    ),
                ],
            )
        }
        "Pacman" | "AUR" if p.installed => Ok(format!(
            "{}\nInstalled files\n{}",
            run("pacman", &["-Qi", "--", id])?,
            run("pacman", &["-Qlq", "--", id])?
        )),
        "Pacman" => {
            validate(&p.repo)?;
            run("pacman", &["-Si", "--", &format!("{}/{id}", p.repo)])
        }
        "Flatpak" => {
            let scope = scope(&p.scope)?;
            if p.installed {
                run("flatpak", &["info", scope, id])
            } else {
                validate(&p.repo)?;
                run("flatpak", &["remote-info", scope, &p.repo, id])
            }
        }
        _ => Ok(format!("{}\n{}\n{}", p.name, p.id, p.description)),
    }
}
pub fn scope(s: &str) -> Result<&'static str> {
    match s {
        "user" => Ok("--user"),
        "system" => Ok("--system"),
        _ => bail!("Unknown Flatpak scope"),
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    #[test]
    fn catalog_keeps_repository_and_description() {
        let rows=catalog("core/foo 1:2-1 [installed]\n    A package\n    description\ncustom/foo 4.0\n    A different build", &HashMap::from([("foo".into(),"1:2-1".into())])).unwrap();
        assert_eq!(rows.len(), 2);
        assert_eq!(rows[0].description, "A package description");
        assert_eq!(rows[1].repo, "custom");
        assert!(rows[0].installed)
    }
    #[test]
    fn preserves_epochs() {
        assert_eq!(
            updates("Pacman", "libfoo 1:1.0-1 -> 2:0.1-2").unwrap()[0].version,
            "1:1.0-1 -> 2:0.1-2"
        )
    }
    #[test]
    fn rejects_diagnostics() {
        assert!(updates("AUR", "error downloading data").is_err())
    }
}

#[cfg(test)]
mod arch_tests {
    use super::*;
    #[test]
    fn pacman_inventory_matches_database() -> Result<()> {
        if !std::path::Path::new("/usr/bin/pacman").is_file() {
            return Ok(());
        }
        let expected = local_versions()?;
        let installed = inventory(false)?;
        ensure!(installed.len() == expected.len(), "Package count mismatch");
        for row in installed {
            ensure!(
                expected.get(&row.id) == Some(&row.version),
                "Unexpected version for {}",
                row.id
            );
        }
        let catalog = repositories()?;
        ensure!(
            catalog.len() == run("pacman", &["-Sl"])?.lines().count(),
            "Missing repository entries"
        );
        let mut pacman = Package::new("Pacman", "pacman", "");
        pacman.installed = true;
        let info = details(pacman)?;
        ensure!(
            info.contains("Required By") && info.contains("/usr/bin/pacman"),
            "Missing installed metadata"
        );
        Ok(())
    }
}
