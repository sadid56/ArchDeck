//! A sync database match describes availability, not installation provenance.
use super::{run, validate};
use crate::models::{Package, Request};
use anyhow::{Context, Result};
use serde::{Deserialize, Serialize};
use std::{collections::HashMap, fs, path::PathBuf, time::SystemTime};

#[derive(Serialize, Deserialize)]
struct Record {
    source: String,
    version: String,
    modified: SystemTime,
}
type Records = HashMap<String, Record>;

fn file() -> Result<PathBuf> {
    Ok(dirs::data_local_dir()
        .context("No local data directory")?
        .join("archdeck/package-origins.json"))
}
fn load() -> Result<Records> {
    match fs::read(file()?) {
        Ok(data) => Ok(serde_json::from_slice(&data)?),
        Err(e) if e.kind() == std::io::ErrorKind::NotFound => Ok(Records::new()),
        Err(e) => Err(e.into()),
    }
}
fn database() -> Result<PathBuf> {
    Ok(PathBuf::from(run("pacman-conf", &["DBPath"])?.trim()).join("local"))
}
fn stamp(db: &std::path::Path, id: &str, version: &str) -> Option<SystemTime> {
    if id.contains('/') || version.contains('/') {
        return None;
    }
    fs::metadata(db.join(format!("{id}-{version}/desc")))
        .ok()?
        .modified()
        .ok()
}
pub fn annotate(items: &mut [Package]) {
    let records = load().unwrap_or_default();
    let db = if records.is_empty() {
        None
    } else {
        database().ok()
    };
    apply(items, &records, db.as_deref());
}
fn apply(items: &mut [Package], records: &Records, db: Option<&std::path::Path>) {
    for p in items {
        if !p.installed || !matches!(p.source.as_str(), "AUR" | "Pacman" | "Chaotic-AUR") {
            continue;
        }
        let origin = records
            .get(&p.id)
            .filter(|r| db.and_then(|d| stamp(d, &p.id, &r.version)) == Some(r.modified))
            .map_or("Unknown", |r| r.source.as_str());
        p.installed_from = origin.into();
        for alt in &mut p.alternatives {
            alt.installed_from = origin.into();
        }
    }
}

pub fn current(id: &str) -> Result<(String, SystemTime)> {
    let row = run("pacman", &["-Q", "--", id])?;
    let version = row
        .trim()
        .strip_prefix(&format!("{id} "))
        .context("Package not installed")?;
    Ok((
        version.into(),
        stamp(&database()?, id, version).context("Missing local package metadata")?,
    ))
}

pub fn record(r: &Request, before: Option<(String, SystemTime)>) -> Result<()> {
    let p = &r.package;
    if !matches!(r.action.as_str(), "install" | "switch" | "remove")
        || !matches!(p.source.as_str(), "Pacman" | "Chaotic-AUR" | "AUR")
    {
        return Ok(());
    }
    validate(&p.id)?;
    let mut records = load()?;
    if r.action == "remove" {
        if !records.contains_key(&p.id) || run("pacman", &["-Qq"])?.lines().any(|id| id == p.id) {
            return Ok(());
        }
        records.remove(&p.id);
    } else {
        let after = current(&p.id)?;
        if before.as_ref() == Some(&after) {
            return Ok(());
        }
        let (version, modified) = after;
        records.insert(
            p.id.clone(),
            Record {
                source: p.source.clone(),
                version,
                modified,
            },
        );
    }
    save(&records)
}

fn save(records: &Records) -> Result<()> {
    let path = file()?;
    let dir = path.parent().context("Missing directory")?;
    fs::create_dir_all(dir)?;
    let mut tmp = tempfile::NamedTempFile::new_in(dir)?;
    serde_json::to_writer(&mut tmp, records)?;
    tmp.persist(path)?;
    Ok(())
}

#[test]
fn only_matching_local_records_establish_origin() {
    let db = tempfile::tempdir().unwrap();
    let pkgdir = db.path().join("demo-1");
    fs::create_dir(&pkgdir).unwrap();
    fs::write(pkgdir.join("desc"), "sample").unwrap();
    let record = Record {
        source: "AUR".into(),
        version: "1".into(),
        modified: stamp(db.path(), "demo", "1").unwrap(),
    };
    let records = Records::from([("demo".to_string(), record)]);
    let mut item = Package::new("Chaotic-AUR", "demo", "2");
    item.installed = true;
    item.alternatives.push(Package::new("AUR", "demo", "2"));
    let mut items = [item];
    apply(&mut items, &records, Some(db.path()));
    assert_eq!(items[0].installed_from, "AUR");
    assert_eq!(items[0].alternatives[0].installed_from, "AUR");
    fs::rename(pkgdir, db.path().join("demo-2")).unwrap();
    apply(&mut items, &records, Some(db.path()));
    assert_eq!(items[0].installed_from, "Unknown");
    assert_eq!(items[0].alternatives[0].installed_from, "Unknown");
}

// Capture only records still matching *before* upgrade. Never infer the origin
// of an unrelated external install from a matching package name.
pub struct Upgrade {
    tracked: Records,
    db: PathBuf,
}
impl Upgrade {
    pub fn capture() -> Result<Self> {
        let db = database()?;
        let mut tracked = load()?;
        tracked.retain(|id, r| stamp(&db, id, &r.version) == Some(r.modified));
        Ok(Self { tracked, db })
    }
    pub fn refresh(self, source: &str) -> Result<()> {
        if self.tracked.is_empty() {
            return Ok(());
        }
        let mut records = load()?;
        let local = super::packages::local_versions()?;
        let sync = run("pacman", &["-Sl"])?;
        let mut repos = HashMap::new();
        for line in sync.lines() {
            let mut words = line.split_whitespace();
            if let (Some(repo), Some(id), Some(version)) =
                (words.next(), words.next(), words.next())
            {
                if self.tracked.contains_key(id) {
                    repos.entry(id).or_insert((repo, version));
                }
            }
        }
        for (id, prev) in self.tracked {
            let Some(version) = local.get(&id) else {
                records.remove(&id);
                continue;
            };
            let Some(modified) = stamp(&self.db, &id, version) else {
                continue;
            };
            if version == &prev.version && prev.modified == modified {
                continue;
            }
            records.remove(&id);
            let next = match repos.get(id.as_str()) {
                Some(&(repo, v)) if source != "AUR" && v == version && same_build(&id, repo) => {
                    if repo == "chaotic-aur" {
                        "Chaotic-AUR"
                    } else {
                        "Pacman"
                    }
                }
                None if matches!(source, "AUR" | "All") && prev.source == "AUR" => "AUR",
                _ => continue,
            };
            records.insert(
                id,
                Record {
                    source: next.into(),
                    version: version.clone(),
                    modified,
                },
            );
        }
        save(&records)
    }
}

fn same_build(id: &str, repo: &str) -> bool {
    let (Ok(local), Ok(sync)) = (
        run("pacman", &["-Qi", "--", id]),
        run("pacman", &["-Si", "--", &format!("{repo}/{id}")]),
    ) else {
        return false;
    };
    fn field<'a>(s: &'a str, name: &str) -> Option<&'a str> {
        s.lines()
            .filter_map(|line| line.split_once(':'))
            .find(|(k, _)| k.trim() == name)
            .map(|(_, v)| v.trim())
            .filter(|v| !v.is_empty())
    }
    ["Packager", "Build Date", "Architecture"]
        .iter()
        .all(|name| field(&local, name).is_some_and(|v| Some(v) == field(&sync, name)))
}
