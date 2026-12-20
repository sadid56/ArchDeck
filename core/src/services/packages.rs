use super::{read, run, validate};
use crate::models::{Package, PageRequest, PageResponse, Request};
use anyhow::{bail, ensure, Context, Result};
use serde::Deserialize;
use std::collections::HashMap;

pub(super) fn local_versions() -> Result<HashMap<String, String>> {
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
        let mut p = Package::new(
            if repo == "chaotic-aur" {
                "Chaotic-AUR"
            } else {
                "Pacman"
            },
            id,
            fields.next().context("Missing version")?,
        );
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
                let mut p = Package::new(
                    if repo == "chaotic-aur" {
                        "Chaotic-AUR"
                    } else {
                        "Pacman"
                    },
                    id,
                    &version,
                );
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
    num_votes: Option<u64>,
    popularity: Option<f64>,
    #[serde(rename = "URL")]
    url: Option<String>,
    license: Option<Vec<String>>,
    depends: Option<Vec<String>>,
    opt_depends: Option<Vec<String>>,
    make_depends: Option<Vec<String>>,
    conflicts: Option<Vec<String>>,
    provides: Option<Vec<String>>,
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

fn recent_aur() -> Result<Vec<String>> {
    #[derive(Deserialize)]
    struct Feed {
        channel: Channel,
    }
    #[derive(Deserialize)]
    struct Channel {
        item: Vec<Item>,
    }
    #[derive(Deserialize)]
    struct Item {
        title: String,
    }
    let xml = run(
        "curl",
        &[
            "-fsS",
            "--max-time",
            "15",
            "--max-filesize",
            "1048576",
            "https://aur.archlinux.org/rss/",
        ],
    )?;
    let names: Vec<_> = quick_xml::de::from_str::<Feed>(&xml)?
        .channel
        .item
        .into_iter()
        .map(|item| item.title)
        .filter(|id| id.len() <= 255 && !id.contains('/') && validate(id).is_ok())
        .take(30)
        .collect();
    ensure!(!names.is_empty(), "Empty AUR feed");
    Ok(names)
}

fn aur_fetch(args: &[&str]) -> Result<AurResult> {
    let data = run("curl", args)?;
    Ok(serde_json::from_str(&data)?)
}

fn aur(query: &str) -> Result<Vec<Package>> {
    let term = query.trim();
    let mut result = if term.is_empty() {
        let params: Vec<String> = recent_aur()?
            .iter()
            .map(|id| format!("arg[]={id}"))
            .collect();
        let mut args = vec![
            "-fsS",
            "--max-time",
            "20",
            "-G",
            "https://aur.archlinux.org/rpc/",
            "--data",
            "v=5&type=info",
        ];
        for p in &params {
            args.extend(["--data-urlencode", p.as_str()]);
        }
        aur_fetch(&args)?
    } else {
        ensure!(
            (2..=128).contains(&term.chars().count()),
            "Enter 2–128 characters"
        );
        let arg = format!("arg={term}");
        let res = aur_fetch(&[
            "-fsS",
            "--max-time",
            "20",
            "-G",
            "https://aur.archlinux.org/rpc/",
            "--data",
            "v=5&type=search&by=name-desc",
            "--data-urlencode",
            &arg,
        ])?;
        if res.error.as_deref() == Some("Too many package results.") {
            aur_fetch(&[
                "-fsS",
                "--max-time",
                "20",
                "-G",
                "https://aur.archlinux.org/rpc/",
                "--data",
                "v=5&type=search&by=name",
                "--data-urlencode",
                &arg,
            ])?
        } else {
            res
        }
    };
    if let Some(error) = result.error {
        if error == "Too many package results." {
            bail!("Too many matching AUR packages. Type a more specific name.");
        }
        bail!("{error}")
    }
    result.results.sort_by(|a, b| {
        b.num_votes
            .unwrap_or(0)
            .cmp(&a.num_votes.unwrap_or(0))
            .then_with(|| {
                b.popularity
                    .unwrap_or(0.0)
                    .partial_cmp(&a.popularity.unwrap_or(0.0))
                    .unwrap_or(std::cmp::Ordering::Equal)
            })
    });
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

#[derive(serde::Serialize)]
pub struct Integrations {
    pub pacman: bool,
    pub helpers: Vec<String>,
    pub firmware: bool,
    pub aur: bool,
    pub flatpak: bool,
    pub chaotic_aur: bool,
}

pub fn integrations() -> Integrations {
    let has = |bin: &str| std::path::Path::new("/usr/bin").join(bin).is_file();
    let helpers: Vec<_> = ["yay", "paru"]
        .into_iter()
        .filter(|bin| has(bin))
        .map(String::from)
        .collect();
    let repos = run("pacman-conf", &["--repo-list"]).ok();
    Integrations {
        pacman: has("pacman") && repos.as_ref().is_some_and(|s| !s.trim().is_empty()),
        aur: !helpers.is_empty(),
        helpers,
        firmware: has("fwupdmgr"),
        flatpak: std::path::Path::new("/usr/bin/flatpak").is_file(),
        chaotic_aur: repos.is_some_and(|raw| raw.lines().any(|l| l.trim() == "chaotic-aur")),
    }
}

#[derive(serde::Serialize)]
pub struct ChaoticStatus {
    pub enabled: bool,
    pub keyring: bool,
    pub mirrorlist: bool,
}

pub fn chaotic_status() -> Result<ChaoticStatus> {
    let enabled = run("pacman-conf", &["--repo-list"])?
        .lines()
        .any(|l| l.trim() == "chaotic-aur");
    let local = local_versions()?;
    Ok(ChaoticStatus {
        enabled,
        keyring: local.contains_key("chaotic-keyring"),
        mirrorlist: local.contains_key("chaotic-mirrorlist"),
    })
}

type CatalogCache = HashMap<String, (std::time::Instant, Vec<Package>)>;

fn catalog_cache() -> &'static std::sync::Mutex<CatalogCache> {
    static CACHE: std::sync::OnceLock<std::sync::Mutex<CatalogCache>> = std::sync::OnceLock::new();
    CACHE.get_or_init(|| std::sync::Mutex::new(HashMap::new()))
}

pub fn invalidate_cache() {
    if let Ok(mut guard) = catalog_cache().lock() {
        guard.clear();
    }
}

fn cached_source(
    action: &str,
    source: &str,
    helper_name: &str,
    query: &str,
) -> Result<Vec<Package>> {
    let key = format!("{action}\0{source}\0{helper_name}\0{query}");
    let ttl = std::time::Duration::from_secs(120);
    if let Ok(guard) = catalog_cache().lock() {
        if let Some((at, items)) = guard.get(&key) {
            if at.elapsed() < ttl {
                return Ok(items.clone());
            }
        }
    }
    let items = list(Request {
        action: action.into(),
        package: Package {
            source: source.into(),
            ..Default::default()
        },
        helper: helper_name.into(),
        query: query.into(),
    })?;
    if let Ok(mut guard) = catalog_cache().lock() {
        guard.retain(|_, (stamp, _)| stamp.elapsed() < ttl);
        if guard.len() >= 32 {
            guard.clear();
        }
        guard.insert(key, (std::time::Instant::now(), items.clone()));
    }
    Ok(items)
}

fn interleave(lists: Vec<Vec<Package>>) -> Vec<Package> {
    let non_empty: Vec<_> = lists.into_iter().filter(|l| !l.is_empty()).collect();
    if non_empty.len() <= 1 {
        return non_empty.into_iter().next().unwrap_or_default();
    }
    let mut merged = Vec::new();
    let chunk = 2;
    let max_len = non_empty.iter().map(|l| l.len()).max().unwrap_or(0);
    for offset in (0..max_len).step_by(chunk) {
        for list in &non_empty {
            if offset < list.len() {
                let end = (offset + chunk).min(list.len());
                merged.extend(list[offset..end].iter().cloned());
            }
        }
    }
    merged
}

fn merge_sources(rows: Vec<Package>, preference: &str) -> Vec<Package> {
    let mut indices = HashMap::<String, usize>::new();
    let mut result = Vec::<Package>::new();
    let rank = |p: &Package| match p.source.as_str() {
        "Pacman"
            if matches!(
                p.repo.as_str(),
                "core"
                    | "extra"
                    | "multilib"
                    | "core-testing"
                    | "extra-testing"
                    | "multilib-testing"
            ) =>
        {
            0
        }
        s if s == preference => 1,
        "Pacman" => 2,
        "Chaotic-AUR" => 3,
        _ => 4,
    };
    for mut p in rows {
        if matches!(p.source.as_str(), "Pacman" | "AUR" | "Chaotic-AUR") {
            if let Some(&i) = indices.get(&p.id) {
                let primary = &mut result[i];
                if rank(&p) < rank(primary) {
                    p.alternatives = std::mem::take(&mut primary.alternatives);
                    std::mem::swap(primary, &mut p);
                }
                primary.alternatives.push(p);
                continue;
            }
            indices.insert(p.id.clone(), result.len());
        }
        result.push(p);
    }
    result
}

fn build_search_regex(query: &str) -> Option<regex::Regex> {
    let pattern = if let Some(inner) = query.strip_prefix('/').and_then(|s| s.strip_suffix('/')) {
        if inner.is_empty() {
            return None;
        }
        inner
    } else if query.chars().any(|c| {
        matches!(
            c,
            '^' | '$' | '*' | '+' | '?' | '|' | '(' | ')' | '[' | ']' | '{' | '}' | '\\'
        )
    }) || query.contains(".*")
    {
        query
    } else {
        return None;
    };
    regex::RegexBuilder::new(pattern)
        .case_insensitive(true)
        .size_limit(1 << 20)
        .build()
        .ok()
}

fn search_rank(pkg: &Package, needle: &str, tokens: &[&str], re: Option<&regex::Regex>) -> u8 {
    let name = pkg.name.to_ascii_lowercase();
    let id = pkg.id.to_ascii_lowercase();
    if let Some(re) = re {
        if let Some(m) = re.find(&pkg.name).or_else(|| re.find(&pkg.id)) {
            if m.start() == 0 && (m.end() == pkg.name.len() || m.end() == pkg.id.len()) {
                return 0;
            }
            if m.start() == 0 {
                return 1;
            }
            return 2;
        }
        return 3;
    }
    if name == needle || id == needle {
        return 0;
    }
    if let Some(first) = tokens.first() {
        if name.starts_with(first) || id.starts_with(first) {
            return 1;
        }
    }
    if tokens.iter().all(|tok| name.contains(tok) || id.contains(tok)) {
        return 2;
    }
    3
}

pub fn list_page(req: PageRequest) -> Result<PageResponse> {
    let action = req.action.as_str();
    let src = req.source.as_str();
    let trimmed = req.query.trim();
    let is_slash_regex = trimmed.starts_with('/') && trimmed.ends_with('/') && trimmed.len() > 2;
    let aur_query = if !is_slash_regex && trimmed.chars().count() >= 2 {
        trimmed
    } else {
        ""
    };

    let mut warnings = Vec::new();
    let all_items = if src == "All" {
        let info = integrations();
        let mut active_sources: Vec<&str> = Vec::new();
        if action == "explore" {
            active_sources.push("Pacman");
            if info.aur {
                active_sources.push("AUR");
            }
            if req.flatpak && info.flatpak {
                active_sources.push("Flatpak");
            }
        } else {
            active_sources.push(if req.identify { "Identified" } else { "Pacman" });
            active_sources.push("Local");
            if req.flatpak && info.flatpak {
                active_sources.push("Flatpak");
            }
        }
        let mut lists = Vec::new();
        for s in active_sources {
            let q = if s == "AUR" { aur_query } else { "" };
            match cached_source(action, s, &req.helper, q) {
                Ok(items) => lists.push(items),
                Err(e) => warnings.push(format!("{s}: {e}")),
            }
        }
        interleave(lists)
    } else {
        let mapped_source = if action == "installed" && src == "Pacman" && req.identify {
            "Identified"
        } else {
            src
        };
        let q = if mapped_source == "AUR" {
            aur_query
        } else {
            ""
        };
        cached_source(action, mapped_source, &req.helper, q)?
    };

    let all_items = if action == "explore" && src == "All" && !req.separate_sources {
        merge_sources(all_items, &req.preference)
    } else {
        all_items
    };
    let compiled_regex = build_search_regex(trimmed);
    let needle = trimmed.to_ascii_lowercase();
    let tokens: Vec<&str> = needle.split_whitespace().collect();
    let matches_fields = |fields: &[&str]| {
        if let Some(re) = &compiled_regex {
            fields.iter().any(|field| re.is_match(field))
        } else {
            tokens
                .iter()
                .all(|tok| fields.iter().any(|field| field.to_ascii_lowercase().contains(tok)))
        }
    };
    let mut filtered: Vec<Package> = if trimmed.is_empty() {
        all_items
    } else {
        all_items
            .into_iter()
            .filter(|p| {
                if action == "explore" && !aur_query.is_empty() && p.source == "AUR" {
                    return true;
                }
                if p.alternatives.iter().any(|alt| {
                    (alt.source == "AUR" && !aur_query.is_empty())
                        || matches_fields(&[
                            p.id.as_str(),
                            p.name.as_str(),
                            alt.repo.as_str(),
                            alt.description.as_str(),
                        ])
                }) {
                    return true;
                }
                matches_fields(&[
                    p.id.as_str(),
                    p.name.as_str(),
                    p.repo.as_str(),
                    p.description.as_str(),
                ])
            })
            .collect()
    };
    if !trimmed.is_empty() {
        filtered.sort_by(|a, b| {
            let ra = search_rank(a, &needle, &tokens, compiled_regex.as_ref());
            let rb = search_rank(b, &needle, &tokens, compiled_regex.as_ref());
            ra.cmp(&rb)
                .then_with(|| a.name.len().cmp(&b.name.len()))
                .then_with(|| a.name.to_ascii_lowercase().cmp(&b.name.to_ascii_lowercase()))
        });
    }

    let page_size = req.page_size.clamp(1, 100);
    let total = filtered.len();
    let total_pages = total.div_ceil(page_size).max(1);
    let page = req.page.clamp(1, total_pages);
    let start = (page - 1) * page_size;
    let end = (start + page_size).min(total);
    let mut items = if start < total {
        filtered[start..end].to_vec()
    } else {
        Vec::new()
    };

    super::origins::annotate(&mut items);
    Ok(PageResponse {
        items,
        warnings,
        total,
        page,
        total_pages,
    })
}

pub fn list(r: Request) -> Result<Vec<Package>> {
    let source = r.package.source.as_str();
    let mut rows = match (r.action.as_str(), source) {
        ("installed", "Pacman") => inventory(false),
        ("installed", "Identified") => inventory(true),
        ("installed", "Chaotic-AUR") => Ok(inventory(false)?
            .into_iter()
            .filter(|p| p.repo == "chaotic-aur")
            .collect()),
        ("explore", "Pacman") => repositories(),
        ("explore", "Chaotic-AUR") => {
            if !chaotic_status()?.enabled {
                return Ok(vec![]);
            }
            Ok(repositories()?
                .into_iter()
                .filter(|p| p.repo == "chaotic-aur")
                .map(|mut p| {
                    p.source = "Chaotic-AUR".into();
                    p
                })
                .collect())
        }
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
    }?;
    if r.action == "updates" && matches!(source, "Pacman" | "AUR") {
        super::origins::annotate(&mut rows);
        if source == "Pacman" && !rows.is_empty() {
            let sync = run("pacman", &["-Sl"])?;
            let mut targets: HashMap<_, _> = rows.iter_mut().map(|p| (p.id.clone(), p)).collect();
            for line in sync.lines() {
                let mut fields = line.split_whitespace();
                if let (Some(repo), Some(id)) = (fields.next(), fields.next()) {
                    if let Some(p) = targets.remove(id) {
                        p.repo = repo.into();
                        if repo == "chaotic-aur" {
                            p.source = "Chaotic-AUR".into();
                        }
                    }
                }
            }
        }
    }
    Ok(rows)
}

fn aur_info(id: &str) -> Result<AurEntry> {
    let res = aur_fetch(&[
        "-fsS",
        "--max-time",
        "20",
        "-G",
        "https://aur.archlinux.org/rpc/",
        "--data",
        "v=5&type=info",
        "--data-urlencode",
        &format!("arg[]={id}"),
    ])?;
    if let Some(error) = res.error {
        bail!("{error}");
    }
    res.results
        .into_iter()
        .find(|entry| entry.name == id)
        .context("Package not found in AUR")
}

pub fn details(p: Package) -> Result<String> {
    if matches!(p.source.as_str(), "Archive" | "AppImage") {
        return Ok(p.description);
    }
    validate(&p.id)?;
    let id = p.id.as_str();
    match p.source.as_str() {
        "PKGBUILD" => {
            // Helpers return package names for updates, including split packages.
            let base = if p.repo.is_empty() {
                aur_info(id)?.package_base
            } else {
                p.repo
            };
            validate(&base)?;
            ensure!(!base.contains('/'), "Invalid AUR package base");
            let raw = run(
                "curl",
                &[
                    "-fsS",
                    "--max-time",
                    "20",
                    "--max-filesize",
                    "524288",
                    "-G",
                    "https://aur.archlinux.org/cgit/aur.git/plain/PKGBUILD",
                    "--data-urlencode",
                    &format!("h={base}"),
                ],
            )?;
            ensure!(
                !raw.trim().is_empty() && !raw.trim_start().starts_with('<'),
                "AUR did not return a PKGBUILD. Try again later."
            );
            Ok(raw)
        }
        "Pacman" | "AUR" | "Chaotic-AUR" if p.installed => run("pacman", &["-Qi", "--", id]),
        "AUR" => {
            let entry = aur_info(id)?;
            let join = |v: Option<Vec<String>>| {
                v.filter(|x| !x.is_empty())
                    .map(|x| x.join("  "))
                    .unwrap_or_else(|| "None".into())
            };
            Ok(format!(
                "Name            : {}\n\
                 Version         : {}\n\
                 Description     : {}\n\
                 URL             : {}\n\
                 Licenses        : {}\n\
                 Maintainer      : {}\n\
                 Votes           : {}\n\
                 Popularity      : {:.2}\n\
                 Depends On      : {}\n\
                 Optional Deps   : {}\n\
                 Make Deps       : {}\n\
                 Conflicts With  : {}\n\
                 Provides        : {}",
                entry.name,
                entry.version,
                entry.description.unwrap_or_else(|| "None".into()),
                entry.url.unwrap_or_else(|| "None".into()),
                join(entry.license),
                entry.maintainer.unwrap_or_else(|| "Orphan".into()),
                entry.num_votes.unwrap_or(0),
                entry.popularity.unwrap_or(0.0),
                join(entry.depends),
                join(entry.opt_depends),
                join(entry.make_depends),
                join(entry.conflicts),
                join(entry.provides),
            ))
        }
        "Pacman" | "Chaotic-AUR" => {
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

fn base64_encode(input: &[u8]) -> String {
    const TABLE: &[u8; 64] = b"ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/";
    let mut out = String::with_capacity(input.len().div_ceil(3) * 4);
    for chunk in input.chunks(3) {
        let b0 = chunk[0] as usize;
        let b1 = *chunk.get(1).unwrap_or(&0) as usize;
        let b2 = *chunk.get(2).unwrap_or(&0) as usize;
        out.push(TABLE[b0 >> 2] as char);
        out.push(TABLE[((b0 & 0x03) << 4) | (b1 >> 4)] as char);
        out.push(if chunk.len() > 1 {
            TABLE[((b1 & 0x0f) << 2) | (b2 >> 6)] as char
        } else {
            '='
        });
        out.push(if chunk.len() > 2 {
            TABLE[b2 & 0x3f] as char
        } else {
            '='
        });
    }
    out
}

fn read_icon_data_uri(path: &std::path::Path) -> Option<String> {
    let meta = std::fs::metadata(path).ok()?;
    if !meta.is_file() || meta.len() > 512 * 1024 {
        return None;
    }
    let ext = path.extension()?.to_str()?.to_ascii_lowercase();
    let mime = match ext.as_str() {
        "svg" => "image/svg+xml",
        "png" => "image/png",
        "webp" => "image/webp",
        _ => return None,
    };
    let bytes = std::fs::read(path).ok()?;
    Some(format!("data:{mime};base64,{}", base64_encode(&bytes)))
}

fn data_roots() -> Vec<std::path::PathBuf> {
    let mut roots: Vec<_> = dirs::data_dir().into_iter().collect();
    if let Some(data) = roots.first() {
        roots.push(data.join("flatpak/exports/share"));
    }
    let paths = std::env::var_os("XDG_DATA_DIRS")
        .filter(|s| !s.is_empty())
        .unwrap_or_else(|| "/usr/local/share:/usr/share".into());
    roots.extend(std::env::split_paths(&paths).filter(|p| p.is_absolute()));
    roots.push("/var/lib/flatpak/exports/share".into());
    roots
}
fn resolve_icon_from_desktop(id: &str, name: &str) -> Option<String> {
    let app_dirs = data_roots().into_iter().map(|p| p.join("applications"));
    let id_lower = id.to_ascii_lowercase();
    let name_lower = name.to_ascii_lowercase();
    let stripped = id_lower
        .trim_end_matches("-bin")
        .trim_end_matches("-git")
        .trim_end_matches("-appimage");

    for dir in app_dirs {
        let Ok(entries) = std::fs::read_dir(&dir) else {
            continue;
        };
        for entry in entries.flatten() {
            let path = entry.path();
            if path.extension().and_then(|e| e.to_str()) != Some("desktop") {
                continue;
            }
            let stem = path
                .file_stem()
                .and_then(|s| s.to_str())
                .unwrap_or("")
                .to_ascii_lowercase();
            let direct_match = stem == id_lower
                || stem == name_lower
                || stem == stripped
                || stem == format!("archdeck-{id_lower}");
            let Ok(content) = std::fs::read_to_string(&path) else {
                continue;
            };
            let mut icon_val = None;
            let mut wm_match = false;
            for line in content.lines() {
                if let Some(v) = line.strip_prefix("Icon=") {
                    icon_val = Some(v.trim().to_string());
                } else if let Some(v) = line.strip_prefix("StartupWMClass=") {
                    let wm = v.trim().to_ascii_lowercase();
                    if wm == id_lower || wm == name_lower || wm == stripped {
                        wm_match = true;
                    }
                } else if let Some(v) = line.strip_prefix("Exec=") {
                    let bin = v
                        .split_whitespace()
                        .next()
                        .and_then(|s| s.rsplit('/').next())
                        .unwrap_or("")
                        .to_ascii_lowercase();
                    if bin == id_lower || bin == stripped {
                        wm_match = true;
                    }
                }
            }
            if (direct_match || wm_match) && icon_val.is_some() {
                return icon_val;
            }
        }
    }
    None
}

fn flatpak_appstream_dirs() -> Vec<std::path::PathBuf> {
    let mut dirs = Vec::new();
    let mut bases = vec![std::path::PathBuf::from("/var/lib/flatpak/appstream")];
    if let Some(h) = dirs::data_dir() {
        bases.insert(0, h.join("flatpak/appstream"));
    }
    for base in bases {
        let Ok(remotes) = std::fs::read_dir(&base) else {
            continue;
        };
        for remote in remotes.flatten() {
            let Ok(arches) = std::fs::read_dir(remote.path()) else {
                continue;
            };
            for arch in arches.flatten() {
                let icons = arch.path().join("active/icons");
                if icons.is_dir() {
                    dirs.push(icons);
                }
            }
        }
    }
    dirs
}

pub fn package_icon(id: &str, name: &str) -> Option<String> {
    static CACHE: std::sync::OnceLock<std::sync::Mutex<HashMap<String, Option<String>>>> =
        std::sync::OnceLock::new();
    let cache = CACHE.get_or_init(|| std::sync::Mutex::new(HashMap::new()));
    let key = format!("{id}\0{name}");
    if let Ok(guard) = cache.lock() {
        if let Some(cached) = guard.get(&key) {
            return cached.clone();
        }
    }

    let app_id = if id.contains('/') {
        id.split('/').nth(1).unwrap_or(id)
    } else {
        id
    };

    let mut candidates = Vec::new();
    if let Some(from_desktop) = resolve_icon_from_desktop(app_id, name) {
        candidates.push(from_desktop);
    }
    for raw in [app_id, id, name] {
        if !raw.is_empty() && !candidates.iter().any(|c| c == raw) {
            candidates.push(raw.to_string());
        }
        let lower = raw.to_ascii_lowercase();
        if !lower.is_empty() && !candidates.contains(&lower) {
            candidates.push(lower.clone());
        }
        let stripped = lower
            .trim_end_matches("-bin")
            .trim_end_matches("-git")
            .trim_end_matches("-appimage")
            .to_string();
        if !stripped.is_empty() && !candidates.contains(&stripped) {
            candidates.push(stripped);
        }
    }

    let icon_roots: Vec<_> = data_roots()
        .into_iter()
        .map(|p| p.join("icons/hicolor"))
        .collect();
    let appstream_roots = flatpak_appstream_dirs();

    let mut found = None;
    'outer: for candidate in &candidates {
        let p = std::path::Path::new(candidate);
        if p.is_absolute() {
            if let Some(uri) = read_icon_data_uri(p) {
                found = Some(uri);
                break 'outer;
            }
        }
        for appstream in &appstream_roots {
            for size in ["128x128", "64x64"] {
                for ext in ["png", "svg"] {
                    let icon_path = appstream.join(size).join(format!("{candidate}.{ext}"));
                    if let Some(uri) = read_icon_data_uri(&icon_path) {
                        found = Some(uri);
                        break 'outer;
                    }
                }
            }
        }
        for root in &icon_roots {
            for (size, ext) in [
                ("scalable", "svg"),
                ("128x128", "png"),
                ("64x64", "png"),
                ("48x48", "png"),
                ("256x256", "png"),
            ] {
                let icon_path = root
                    .join(size)
                    .join("apps")
                    .join(format!("{candidate}.{ext}"));
                if let Some(uri) = read_icon_data_uri(&icon_path) {
                    found = Some(uri);
                    break 'outer;
                }
            }
        }
        for ext in ["svg", "png"] {
            let papirus = std::path::Path::new("/usr/share/icons/Papirus/64x64/apps")
                .join(format!("{candidate}.{ext}"));
            if let Some(uri) = read_icon_data_uri(&papirus) {
                found = Some(uri);
                break 'outer;
            }
            let pixmap =
                std::path::Path::new("/usr/share/pixmaps").join(format!("{candidate}.{ext}"));
            if let Some(uri) = read_icon_data_uri(&pixmap) {
                found = Some(uri);
                break 'outer;
            }
        }
    }

    if let Ok(mut guard) = cache.lock() {
        if guard.len() >= 256 {
            guard.clear();
        }
        guard.insert(key, found.clone());
    }
    found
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
            info.contains("Required By") && info.contains("Installed Size"),
            "Missing installed metadata"
        );
        Ok(())
    }
}

#[test]
fn merge_only_exact_native_matches() {
    let aur = Package::new("AUR", "demo", "2");
    let chaotic = Package::new("Chaotic-AUR", "demo", "1");
    let mut official = Package::new("Pacman", "demo", "1");
    official.repo = "extra".into();
    let mut rows = vec![
        aur,
        Package::new("Flatpak", "demo", "1"),
        chaotic,
        Package::new("AUR", "demo-git", "1"),
    ];
    let merged = merge_sources(rows.clone(), "Automatic");
    assert_eq!(merged.len(), 3);
    assert_eq!(merged[0].source, "Chaotic-AUR");
    assert_eq!(merged[0].alternatives[0].version, "2");
    assert_eq!(merge_sources(rows.clone(), "AUR")[0].source, "AUR");
    rows.push(official);
    let merged = merge_sources(rows, "AUR");
    assert_eq!(merged[0].repo, "extra");
    assert_eq!(merged[0].alternatives.len(), 2);
}

#[test]
fn search_regex_detection() {
    assert!(build_search_regex("prometheus wireguard").is_none());
    let re = build_search_regex("^prometheus-.*wireguard").unwrap();
    assert!(re.is_match("prometheus-wireguard-exporter"));
    assert!(!re.is_match("other-prometheus-wireguard"));
    let wrapped = build_search_regex("/vim|neovim/").unwrap();
    assert!(wrapped.is_match("Neovim"));
    assert!(build_search_regex("/[invalid/").is_none());
}

#[test]
fn search_rank_orders_exact_then_prefix_then_contains_then_desc() {
    let mk = |name: &str, desc: &str| {
        let mut p = Package::new("Pacman", name, "1");
        p.description = desc.into();
        p
    };
    let items = [
        mk("playerctl", "controls vlc"),
        mk("libvlc", "VLC library"),
        mk("vlc-cli", "VLC command line"),
        mk("vlc", "media player"),
    ];
    let mut ranked: Vec<_> = items.iter().collect();
    let tokens = ["vlc"];
    ranked.sort_by(|a, b| {
        search_rank(a, "vlc", &tokens, None)
            .cmp(&search_rank(b, "vlc", &tokens, None))
            .then_with(|| a.name.len().cmp(&b.name.len()))
    });
    let names: Vec<&str> = ranked.iter().map(|p| p.name.as_str()).collect();
    assert_eq!(names, vec!["vlc", "vlc-cli", "libvlc", "playerctl"]);
}
