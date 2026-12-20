use super::{read, run, validate};
use anyhow::{bail, ensure, Context, Result};
use serde::{Deserialize, Serialize};
use std::path::Path;

use walkdir::WalkDir;

#[derive(Serialize)]
pub struct MaintenanceStats {
    pub cache_size: String,
    pub orphans_count: Option<usize>,
    pub journal_size: String,
    pub standard_mirrors: bool,
    pub mirror_age_days: Option<u64>,
    pub db_locked: Option<bool>,
    pub db_lock: Option<super::safety::LockReview>,
}

#[derive(Serialize)]
pub struct MirrorEntry {
    pub repo: String,
    pub url: String,
    pub host: String,
    pub latency_ms: Option<u64>,
}

fn mirror_host_port(url: &str) -> Option<(String, u16)> {
    let (rest, default_port) = if let Some(r) = url.strip_prefix("https://") {
        (r, 443)
    } else {
        (url.strip_prefix("http://")?, 80)
    };
    let authority = rest.split('/').next()?;
    let host_port = authority.rsplit('@').next()?;
    if let Some(bracketed) = host_port.strip_prefix('[') {
        let end = bracketed.find(']')?;
        let host = &bracketed[..end];
        let port = bracketed[end + 1..]
            .strip_prefix(':')
            .and_then(|p| p.parse().ok())
            .unwrap_or(default_port);
        Some((host.to_string(), port))
    } else if let Some((host, port)) = host_port.rsplit_once(':') {
        Some((host.to_string(), port.parse().ok().unwrap_or(default_port)))
    } else {
        Some((host_port.to_string(), default_port))
    }
}

fn ping_mirror(url: &str) -> Option<u64> {
    use std::net::{TcpStream, ToSocketAddrs};
    use std::time::{Duration, Instant};

    let (host, port) = mirror_host_port(url)?;
    let addr = (host.as_str(), port).to_socket_addrs().ok()?.next()?;
    let start = Instant::now();
    TcpStream::connect_timeout(&addr, Duration::from_secs(3)).ok()?;
    Some(start.elapsed().as_millis() as u64)
}

pub fn mirrors() -> Result<Vec<MirrorEntry>> {
    let repos = run("pacman-conf", &["--repo-list"])?;
    let mut seen_hosts = std::collections::HashSet::new();
    let mut targets: Vec<(String, String, String)> = Vec::new();

    for repo in repos.lines().map(str::trim).filter(|r| !r.is_empty()) {
        let Ok(servers) = run("pacman-conf", &["--repo", repo, "Server"]) else {
            continue;
        };
        let label = match repo {
            "core" | "extra" | "multilib" => "Official".to_string(),
            other => other.to_string(),
        };
        for url in servers.lines().map(str::trim) {
            if !(url.starts_with("http://") || url.starts_with("https://")) {
                continue;
            }
            let Some((host, _)) = mirror_host_port(url) else {
                continue;
            };
            if seen_hosts.insert(format!("{label}:{host}")) {
                targets.push((label.clone(), url.to_string(), host));
            }
        }
    }

    let entries = std::thread::scope(|s| {
        let handles: Vec<_> = targets
            .into_iter()
            .take(25)
            .map(|(repo, url, host)| {
                s.spawn(move || {
                    let latency_ms = ping_mirror(&url);
                    MirrorEntry {
                        repo,
                        url,
                        host,
                        latency_ms,
                    }
                })
            })
            .collect();
        handles.into_iter().filter_map(|h| h.join().ok()).collect()
    });
    Ok(entries)
}

fn format_bytes(bytes: u64) -> String {
    if bytes >= 1024 * 1024 * 1024 {
        format!("{:.1} GiB", bytes as f64 / (1024.0 * 1024.0 * 1024.0))
    } else {
        format!("{:.1} MiB", bytes as f64 / 1048576.0)
    }
}

pub fn cache_bytes() -> Option<u64> {
    let dirs = run("pacman-conf", &["CacheDir"]).ok()?;
    let paths: Vec<&str> = dirs
        .lines()
        .filter(|s| Path::new(s).is_absolute())
        .collect();
    if paths.is_empty() {
        return None;
    }
    // `du` exits with code 1 if unreadable alpm `download-*` temp dirs exist,
    // while still reporting the total size of readable package files on stdout.
    let out = std::process::Command::new("/usr/bin/du")
        .args(["-sb", "--"])
        .args(&paths)
        .env("LC_ALL", "C")
        .stdin(std::process::Stdio::null())
        .stderr(std::process::Stdio::null())
        .output()
        .ok()?;
    if !out.status.success() && out.status.code() != Some(1) {
        return None;
    }
    let raw = String::from_utf8_lossy(&out.stdout);
    let mut total = 0u64;
    let mut found = false;
    for line in raw.lines() {
        if let Some(n) = line
            .split_whitespace()
            .next()
            .and_then(|s| s.parse::<u64>().ok())
        {
            total = total.checked_add(n)?;
            found = true;
        }
    }
    found.then_some(total)
}

fn mirror_includes(conf: &str) -> Vec<&Path> {
    let mut official = false;
    let mut paths = Vec::new();
    for raw in conf.lines() {
        let line = raw.split('#').next().unwrap_or("").trim();
        if line.starts_with('[') {
            official = matches!(
                line,
                "[core]"
                    | "[extra]"
                    | "[multilib]"
                    | "[core-testing]"
                    | "[extra-testing]"
                    | "[multilib-testing]"
            );
        } else if official {
            if let Some((key, value)) = line.split_once('=') {
                let path = Path::new(value.trim());
                if key.trim() == "Include" && path.is_absolute() && !paths.contains(&path) {
                    paths.push(path);
                }
            }
        }
    }
    paths
}
pub fn mirror_status() -> (bool, Option<u64>) {
    let conf = std::fs::read_to_string("/etc/pacman.conf").unwrap_or_default();
    let paths = mirror_includes(&conf);
    let standard = paths.as_slice() == [Path::new("/etc/pacman.d/mirrorlist")];
    let age = paths
        .into_iter()
        .filter_map(|p| std::fs::metadata(p).ok()?.modified().ok()?.elapsed().ok())
        .max()
        .map(|d| d.as_secs() / 86400);
    (standard, age)
}
pub fn journal_bytes() -> Option<u64> {
    parse_journal(&run("journalctl", &["--disk-usage"]).ok()?)
}
fn parse_journal(raw: &str) -> Option<u64> {
    raw.split_whitespace().find_map(|part| {
        let val = part.trim_end_matches('.');
        let (number, unit) = val.split_at(val.find(|c: char| !c.is_ascii_digit() && c != '.')?);
        let power = match unit {
            "B" => 0,
            "K" | "KiB" => 1,
            "M" | "MiB" => 2,
            "G" | "GiB" => 3,
            "T" | "TiB" => 4,
            _ => return None,
        };
        Some((number.parse::<f64>().ok()? * 1024f64.powi(power)) as u64)
    })
}
#[test]
fn runtime_paths_and_journal() {
    assert_eq!(mirror_includes("[core]\nInclude = /custom/main\n[extra]\nInclude=/custom/main\n[chaotic-aur]\nInclude=/other"),[Path::new("/custom/main")]);
    assert_eq!(
        parse_journal("Archived and active journals take up 1.5G in the file system."),
        Some(1536 << 20)
    );
    assert_eq!(parse_journal("Unavailable"), None);
}

pub fn maintenance_stats() -> MaintenanceStats {
    let cache_size = cache_bytes()
        .map(format_bytes)
        .unwrap_or_else(|| "—".into());
    let orphans_count = orphans().ok().map(|o| o.len());
    let journal_size = journal_bytes()
        .map(format_bytes)
        .unwrap_or_else(|| "—".into());
    let (standard_mirrors, mirror_age_days) = mirror_status();
    let review = super::safety::lock_review();
    let db_locked = review.as_ref().ok().map(Option::is_some);
    let db_lock = review.ok().flatten();
    MaintenanceStats {
        cache_size,
        orphans_count,
        journal_size,
        standard_mirrors,
        mirror_age_days,
        db_locked,
        db_lock,
    }
}

#[derive(Serialize)]
pub struct OverviewStats {
    pub cache_size: String,
    pub orphans_count: Option<usize>,
    pub failed_units: Option<usize>,
    pub kernel: String,
    pub uptime: String,
    pub boot_pct: u64,
    pub boot_avail: String,
    pub disk_pct: u64,
    pub disk_avail: String,
}

fn format_uptime() -> String {
    let Ok(raw) = std::fs::read_to_string("/proc/uptime") else {
        return "—".into();
    };
    let secs = raw
        .split_whitespace()
        .next()
        .and_then(|s| s.parse::<f64>().ok())
        .unwrap_or(0.0) as u64;
    let days = secs / 86400;
    let hours = (secs % 86400) / 3600;
    let mins = (secs % 3600) / 60;
    if days > 0 {
        format!("{days}d {hours}h")
    } else if hours > 0 {
        format!("{hours}h {mins}m")
    } else {
        format!("{mins}m")
    }
}

fn disk_usage(mount: &str) -> (u64, String) {
    let Ok(raw) = run("df", &["--output=pcent,avail", "-h", mount]) else {
        return (0, "—".into());
    };
    let Some(row) = raw.lines().nth(1) else {
        return (0, "—".into());
    };
    let mut parts = row.split_whitespace();
    let pct = parts
        .next()
        .and_then(|s| s.strip_suffix('%'))
        .and_then(|s| s.parse::<u64>().ok())
        .unwrap_or(0);
    let avail = parts.next().unwrap_or("—").to_string();
    (pct, avail)
}

pub fn overview_stats() -> OverviewStats {
    let cache_size = cache_bytes()
        .map(format_bytes)
        .unwrap_or_else(|| "—".into());
    let orphans_count = orphans().ok().map(|o| o.len());
    let failed_units = run(
        "systemctl",
        &[
            "list-units",
            "--type=service",
            "--state=failed",
            "--plain",
            "--no-legend",
            "--no-pager",
            "--full",
        ],
    )
    .ok()
    .map(|raw| raw.lines().filter(|s| !s.trim().is_empty()).count());
    let kernel = std::fs::read_to_string("/proc/sys/kernel/osrelease")
        .map(|s| s.trim().to_string())
        .unwrap_or_else(|_| "—".into());
    let uptime = format_uptime();
    let (boot_pct, boot_avail) = disk_usage("/boot");
    let (disk_pct, disk_avail) = disk_usage("/");

    OverviewStats {
        cache_size,
        orphans_count,
        failed_units,
        kernel,
        uptime,
        boot_pct,
        boot_avail,
        disk_pct,
        disk_avail,
    }
}

#[derive(Serialize, Debug, PartialEq)]
pub struct ServiceUnit {
    pub name: String,
    pub load: String,
    pub active: String,
    pub sub: String,
    pub description: String,
    pub enabled: String,
}

pub fn parse_services(raw: &str) -> Vec<ServiceUnit> {
    raw.lines()
        .filter(|l| !l.trim().is_empty())
        .filter_map(|line| {
            let mut parts = line.split_whitespace();
            let name = parts.next()?.to_string();
            let load = parts.next()?.to_string();
            let active = parts.next()?.to_string();
            let sub = parts.next()?.to_string();
            let description = parts.collect::<Vec<_>>().join(" ");
            Some(ServiceUnit {
                name,
                load,
                active,
                sub,
                description,
                enabled: String::new(),
            })
        })
        .collect()
}

pub fn services() -> Result<Vec<ServiceUnit>> {
    let raw = run(
        "systemctl",
        &[
            "list-units",
            "--type=service",
            "--all",
            "--plain",
            "--no-legend",
            "--no-pager",
            "--full",
        ],
    )?;
    let mut unit_states = std::collections::HashMap::new();
    if let Ok(files) = run(
        "systemctl",
        &[
            "list-unit-files",
            "--type=service",
            "--plain",
            "--no-legend",
            "--no-pager",
        ],
    ) {
        for line in files.lines() {
            let mut cols = line.split_whitespace();
            if let (Some(name), Some(state)) = (cols.next(), cols.next()) {
                unit_states.insert(name.to_string(), state.to_string());
            }
        }
    }
    let mut units = parse_services(&raw);
    for u in &mut units {
        if let Some(state) = unit_states.get(&u.name) {
            u.enabled = state.clone();
        }
    }
    Ok(units)
}

pub fn valid_service(id: &str) -> Result<()> {
    validate(id)?;
    ensure!(
        !id.contains('/') && id.ends_with(".service"),
        "Select a valid .service unit"
    );
    Ok(())
}

pub fn logs(source: &str, unit: &str) -> Result<String> {
    if !unit.is_empty() {
        validate(unit)?;
        ensure!(
            !unit.contains('/') && unit.ends_with(".service"),
            "Invalid service unit"
        );
        return run(
            "journalctl",
            &[
                "--boot",
                "--no-pager",
                "--lines=100",
                "--output=short-iso",
                "--unit",
                unit,
            ],
        );
    }
    match source {
        "boot-errors" => run(
            "journalctl",
            &[
                "--boot",
                "--priority=err",
                "--no-pager",
                "--lines=200",
                "--output=short-iso",
            ],
        ),
        "boot-all" => run(
            "journalctl",
            &["--boot", "--no-pager", "--lines=200", "--output=short-iso"],
        ),
        "kernel" => run(
            "journalctl",
            &[
                "--boot",
                "--dmesg",
                "--no-pager",
                "--lines=200",
                "--output=short-iso",
            ],
        ),
        "pacman" => {
            let path = run("pacman-conf", &["LogFile"])?;
            ensure!(
                Path::new(path.trim()).is_absolute(),
                "Invalid Pacman log path"
            );
            run("tail", &["-n", "200", "--", path.trim()])
        }
        _ => bail!("Unsupported log source"),
    }
}

#[derive(Serialize)]
pub struct ConfigStatus {
    pub files: Vec<String>,
    pub skipped: usize,
}

pub fn valid_config_merge(path: &str) -> Result<String> {
    checked_config(Path::new("/etc"), Path::new(path))
}

fn checked_config(root: &Path, pending: &Path) -> Result<String> {
    let relative = pending
        .strip_prefix(root)
        .context("Expected a configuration under /etc")?;
    let name = relative.to_str().context("Invalid configuration path")?;
    validate(name)?;
    let base = name
        .strip_suffix(".pacnew")
        .or_else(|| name.strip_suffix(".pacsave"))
        .context("Invalid configuration file")?;
    validate(base)?;
    let target = root.join(base);
    ensure!(
        pending.is_file() && pending.canonicalize()? == pending,
        "Expected a regular configuration file without symlinks"
    );
    match target.symlink_metadata() {
        Ok(meta) => ensure!(
            meta.is_file(),
            "Active configuration must be a regular file"
        ),
        Err(e) if e.kind() == std::io::ErrorKind::NotFound => (),
        Err(e) => return Err(e.into()),
    }
    #[cfg(target_os = "linux")]
    if root == Path::new("/etc") {
        use std::os::unix::fs::MetadataExt;
        for entry in pending.ancestors() {
            let meta = entry.symlink_metadata()?;
            ensure!(
                meta.uid() == 0 && meta.mode() & 0o022 == 0,
                "Untrusted configuration path"
            );
        }
    }
    Ok(target.to_string_lossy().into_owned())
}

#[test]
fn config_paths_are_scoped() {
    let temp = tempfile::tempdir().unwrap();
    let root = temp.path().canonicalize().unwrap();
    for ext in ["pacnew", "pacsave"] {
        let pending = root.join(format!("example.{ext}"));
        std::fs::write(&pending, "new").unwrap();
        assert_eq!(
            checked_config(&root, &pending).unwrap(),
            root.join("example").to_str().unwrap()
        );
    }
    for bad in [
        "../escape.pacnew",
        "example",
        "..pacnew",
        "missing.pacsave",
        "/tmp/outside.pacnew",
    ] {
        assert!(checked_config(&root, &root.join(bad)).is_err());
    }
    #[cfg(unix)]
    {
        std::os::unix::fs::symlink(root.join("example.pacnew"), root.join("example")).unwrap();
        assert!(checked_config(&root, &root.join("example.pacnew")).is_err());
        std::os::unix::fs::symlink(root.join("example.pacnew"), root.join("link.pacnew")).unwrap();
        assert!(checked_config(&root, &root.join("link.pacnew")).is_err());
    }
}

pub fn config_diff(path: &str) -> Result<String> {
    let base = valid_config_merge(path)?;
    if !Path::new(&base).exists() {
        return std::fs::read_to_string(path)
            .map(|c| format!("Active file {base} does not exist.\n\n{c}"))
            .map_err(Into::into);
    }
    let out = read("diff", &["-u", "--", &base, path], &[1])?;
    if out.trim().is_empty() {
        Ok("No differences found between active config and pending file.".into())
    } else {
        Ok(out)
    }
}

pub fn configs() -> ConfigStatus {
    let (files, skipped) = config_files();
    ConfigStatus { files, skipped }
}

pub fn orphans() -> Result<Vec<String>> {
    Ok(read("pacman", &["-Qtdq"], &[1])?
        .lines()
        .map(String::from)
        .collect())
}
pub fn config_files() -> (Vec<String>, usize) {
    let mut skipped = 0;
    let configs = WalkDir::new("/etc")
        .into_iter()
        .filter_map(|r| r.map_err(|_| skipped += 1).ok())
        .filter(|e| {
            e.file_type().is_file()
                && matches!(
                    e.path().extension().and_then(|x| x.to_str()),
                    Some("pacnew" | "pacsave")
                )
        })
        .map(|e| e.path().display().to_string())
        .collect();
    (configs, skipped)
}
#[derive(Deserialize)]
struct Rss {
    channel: Channel,
}
#[derive(Deserialize)]
struct Channel {
    item: Vec<News>,
}
#[derive(Deserialize, Serialize)]
pub struct News {
    pub title: String,
    pub link: String,
}
pub fn news() -> Result<Vec<News>> {
    let feed = run(
        "curl",
        &[
            "-fsS",
            "--max-time",
            "15",
            "https://archlinux.org/feeds/news/",
        ],
    )?;
    Ok(quick_xml::de::from_str::<Rss>(&feed)?
        .channel
        .item
        .into_iter()
        .filter(|item| item.link.starts_with("https://archlinux.org/news/"))
        .take(5)
        .collect())
}
#[derive(Serialize)]
pub struct FirewallService {
    pub name: String,
    pub active: String,
    pub load: String,
}

#[derive(Serialize)]
pub struct FilePermission {
    pub path: String,
    pub ok: bool,
    pub detail: String,
}

#[derive(Serialize)]
pub struct SecurityStatus {
    pub firewalls: Vec<FirewallService>,
    pub permissions: Vec<FilePermission>,
    pub arch_audit_installed: bool,
}

fn firewall_state(name: &str, raw: &str) -> FirewallService {
    let field = |key: &str| {
        raw.lines()
            .find_map(|l| l.strip_prefix(key))
            .unwrap_or("unknown")
            .trim()
            .to_string()
    };
    FirewallService {
        name: name.into(),
        active: field("ActiveState="),
        load: field("LoadState="),
    }
}
#[test]
fn firewall_properties_are_named() {
    let state = firewall_state("ufw", "LoadState=loaded\nActiveState=failed");
    assert_eq!(state.active, "failed");
    assert_eq!(state.load, "loaded");
    assert_eq!(firewall_state("ufw", "").active, "unknown");
}
pub fn security_status() -> SecurityStatus {
    use std::os::unix::fs::MetadataExt;
    let firewalls = ["ufw", "firewalld", "nftables"]
        .into_iter()
        .map(|service| {
            let out = run(
                "systemctl",
                &["show", service, "--property=ActiveState,LoadState"],
            )
            .unwrap_or_default();
            firewall_state(service, &out)
        })
        .collect();

    let permissions = [
        "/etc/passwd",
        "/etc/group",
        "/etc/shadow",
        "/etc/pacman.conf",
        "/etc/fstab",
    ]
    .iter()
    .map(|path| match std::fs::metadata(path) {
        Ok(meta) => {
            let mode = meta.mode() & 0o7777;
            let bad = meta.uid() != 0
                || (meta.mode() & 0o022 != 0)
                || (*path == "/etc/shadow" && (meta.mode() & 0o004 != 0));
            FilePermission {
                path: (*path).into(),
                ok: !bad,
                detail: format!("UID {} · {:04o}", meta.uid(), mode),
            }
        }
        Err(e) => FilePermission {
            path: (*path).into(),
            ok: false,
            detail: e.to_string(),
        },
    })
    .collect();

    SecurityStatus {
        firewalls,
        permissions,
        arch_audit_installed: Path::new("/usr/bin/arch-audit").is_file(),
    }
}

#[derive(Serialize)]
pub struct UfwRule {
    pub action: String,
    pub proto: String,
    pub port: String,
    pub from: String,
    pub direction: String,
    pub comment: String,
    pub v6: bool,
}

#[derive(Serialize)]
pub struct FirewallDetails {
    pub name: String,
    pub ufw_rules: Vec<UfwRule>,
    pub config_preview: Option<String>,
}

fn decode_hex_comment(hex: &str) -> String {
    if !hex.len().is_multiple_of(2) {
        return String::new();
    }
    let bytes: Option<Vec<u8>> = (0..hex.len())
        .step_by(2)
        .map(|i| u8::from_str_radix(&hex[i..i + 2], 16).ok())
        .collect();
    bytes
        .and_then(|b| String::from_utf8(b).ok())
        .unwrap_or_default()
}

fn parse_ufw_rules(raw: &str, v6: bool) -> Vec<UfwRule> {
    raw.lines()
        .filter_map(|line| {
            let rest = line.trim().strip_prefix("### tuple ### ")?;
            let parts: Vec<&str> = rest.split_whitespace().collect();
            if parts.len() < 7 {
                return None;
            }
            let comment = parts
                .iter()
                .find_map(|p| p.strip_prefix("comment="))
                .map(decode_hex_comment)
                .unwrap_or_default();
            Some(UfwRule {
                action: parts[0].to_string(),
                proto: parts[1].to_string(),
                port: parts[2].to_string(),
                from: parts[5].to_string(),
                direction: parts[6].to_string(),
                comment,
                v6,
            })
        })
        .collect()
}

pub fn valid_ufw_rule(action: &str, spec: &str) -> Result<()> {
    ensure!(
        matches!(action, "allow" | "deny" | "limit" | "reject"),
        "Unsupported firewall rule action"
    );
    let (port_part, proto_part) = match spec.split_once('/') {
        Some((p, proto)) => (p, Some(proto)),
        None => (spec, None),
    };
    if let Some(proto) = proto_part {
        ensure!(matches!(proto, "tcp" | "udp"), "Unsupported protocol");
    }
    let parse_port = |s: &str| -> Result<u16> {
        ensure!(
            !s.is_empty() && s.bytes().all(|b| b.is_ascii_digit()),
            "Enter a valid port number"
        );
        let p: u16 = s.parse().context("Port out of range")?;
        ensure!(p >= 1, "Port must be at least 1");
        Ok(p)
    };
    if let Some((start, end)) = port_part.split_once(':') {
        let a = parse_port(start)?;
        let b = parse_port(end)?;
        ensure!(a < b, "Invalid port range");
    } else {
        parse_port(port_part)?;
    }
    Ok(())
}

pub fn valid_firewalld_port(spec: &str) -> Result<()> {
    let (port_part, proto) = spec
        .split_once('/')
        .context("Use format port/tcp or port/udp")?;
    ensure!(matches!(proto, "tcp" | "udp"), "Unsupported protocol");
    let parse_port = |s: &str| -> Result<u16> {
        ensure!(
            !s.is_empty() && s.bytes().all(|b| b.is_ascii_digit()),
            "Enter a valid port number"
        );
        let p: u16 = s.parse().context("Port out of range")?;
        ensure!(p >= 1, "Port must be at least 1");
        Ok(p)
    };
    if let Some((start, end)) = port_part.split_once('-') {
        let a = parse_port(start)?;
        let b = parse_port(end)?;
        ensure!(a < b, "Invalid port range");
    } else {
        parse_port(port_part)?;
    }
    Ok(())
}

pub fn firewall_details(name: &str) -> Result<FirewallDetails> {
    match name {
        "ufw" => {
            let mut rules = Vec::new();
            for (path, v6) in [
                ("/etc/ufw/user.rules", false),
                ("/etc/ufw/user6.rules", true),
            ] {
                match std::fs::read_to_string(path) {
                    Ok(raw) => rules.extend(parse_ufw_rules(&raw, v6)),
                    Err(e) if v6 && e.kind() == std::io::ErrorKind::NotFound => (),
                    Err(e) => {
                        bail!("Cannot read {path}: {e}. Use Live status for privileged inspection.")
                    }
                }
            }
            Ok(FirewallDetails {
                name: name.into(),
                ufw_rules: rules,
                config_preview: None,
            })
        }
        "nftables" => Ok(FirewallDetails {
            name: name.into(),
            ufw_rules: Vec::new(),
            config_preview: std::fs::read_to_string("/etc/nftables.conf").ok(),
        }),
        "firewalld" => Ok(FirewallDetails {
            name: name.into(),
            ufw_rules: Vec::new(),
            config_preview: std::fs::read_to_string("/etc/firewalld/zones/public.xml").ok(),
        }),
        _ => bail!("Unsupported firewall"),
    }
}

pub fn arch_audit() -> Result<String> {
    run("arch-audit", &[])
}

pub fn security() -> String {
    ["firewalld", "ufw"]
        .iter()
        .map(|service| {
            format!(
                "{service} service: {}",
                run(
                    "systemctl",
                    &[
                        "show",
                        service,
                        "--property=ActiveState,LoadState",
                        "--value"
                    ]
                )
                .unwrap_or_else(|e| e.to_string())
                .trim()
            )
        })
        .collect::<Vec<_>>()
        .join("\n")
}

#[derive(Serialize)]
#[serde(rename_all = "camelCase")]
pub struct DependencyStatus {
    pub id: &'static str,
    pub package: &'static str,
    pub binary: &'static str,
    pub feature: &'static str,
    pub required: bool,
    pub installed: bool,
    pub source: &'static str,
    pub alternative_of: Option<&'static str>,
}

struct DependencySpec {
    id: &'static str,
    package: &'static str,
    binary: &'static str,
    feature: &'static str,
    required: bool,
    source: &'static str,
    alternative_of: Option<&'static str>,
}

const DEPENDENCY_SPECS: &[DependencySpec] = &[
    DependencySpec {
        id: "pacman",
        package: "pacman",
        binary: "/usr/bin/pacman",
        feature: "Core package management",
        required: true,
        source: "Native",
        alternative_of: None,
    },
    DependencySpec {
        id: "pacman-contrib",
        package: "pacman-contrib",
        binary: "/usr/bin/paccache",
        feature: "Package cache cleanup & update checks",
        required: true,
        source: "Native",
        alternative_of: None,
    },
    DependencySpec {
        id: "libnotify",
        package: "libnotify",
        binary: "/usr/bin/notify-send",
        feature: "Desktop notifications",
        required: true,
        source: "Native",
        alternative_of: None,
    },
    DependencySpec {
        id: "libarchive",
        package: "libarchive",
        binary: "/usr/bin/bsdtar",
        feature: "Local archive inspection & install",
        required: true,
        source: "Native",
        alternative_of: None,
    },
    DependencySpec {
        id: "yay",
        package: "yay",
        binary: "/usr/bin/yay",
        feature: "AUR search, install & updates",
        required: false,
        source: "AUR",
        alternative_of: Some("aur-helper"),
    },
    DependencySpec {
        id: "paru",
        package: "paru",
        binary: "/usr/bin/paru",
        feature: "AUR search, install & updates",
        required: false,
        source: "AUR",
        alternative_of: Some("aur-helper"),
    },
    DependencySpec {
        id: "flatpak",
        package: "flatpak",
        binary: "/usr/bin/flatpak",
        feature: "Flatpak applications",
        required: false,
        source: "Native",
        alternative_of: None,
    },
    DependencySpec {
        id: "arch-audit",
        package: "arch-audit",
        binary: "/usr/bin/arch-audit",
        feature: "Vulnerability reports",
        required: false,
        source: "Native",
        alternative_of: None,
    },
    DependencySpec {
        id: "ufw",
        package: "ufw",
        binary: "/usr/bin/ufw",
        feature: "UFW firewall management",
        required: false,
        source: "Native",
        alternative_of: Some("firewall"),
    },
    DependencySpec {
        id: "firewalld",
        package: "firewalld",
        binary: "/usr/bin/firewall-cmd",
        feature: "firewalld status & port management",
        required: false,
        source: "Native",
        alternative_of: Some("firewall"),
    },
    DependencySpec {
        id: "reflector",
        package: "reflector",
        binary: "/usr/bin/reflector",
        feature: "Mirror ranking",
        required: false,
        source: "Native",
        alternative_of: None,
    },
    DependencySpec {
        id: "fwupd",
        package: "fwupd",
        binary: "/usr/bin/fwupdmgr",
        feature: "Firmware updates",
        required: false,
        source: "Native",
        alternative_of: None,
    },
    DependencySpec {
        id: "meld",
        package: "meld",
        binary: "/usr/bin/meld",
        feature: "Visual pacnew/pacsave diff",
        required: false,
        source: "Native",
        alternative_of: None,
    },
    DependencySpec {
        id: "squashfs-tools",
        package: "squashfs-tools",
        binary: "/usr/bin/sqfscat",
        feature: "AppImage icon extraction",
        required: false,
        source: "Native",
        alternative_of: None,
    },
    DependencySpec {
        id: "dkms",
        package: "dkms",
        binary: "/usr/bin/dkms",
        feature: "Kernel module diagnostics",
        required: false,
        source: "Native",
        alternative_of: None,
    },
    DependencySpec {
        id: "rebuild-detector",
        package: "rebuild-detector",
        binary: "/usr/bin/checkrebuild",
        feature: "Rebuild-needed package detection",
        required: false,
        source: "Native",
        alternative_of: None,
    },
];

pub fn is_native_dependency(package: &str) -> bool {
    DEPENDENCY_SPECS
        .iter()
        .any(|spec| spec.source == "Native" && spec.package == package)
}

pub fn dependencies() -> Vec<DependencyStatus> {
    DEPENDENCY_SPECS
        .iter()
        .map(|spec| DependencyStatus {
            id: spec.id,
            package: spec.package,
            binary: spec.binary,
            feature: spec.feature,
            required: spec.required,
            installed: Path::new(spec.binary).is_file(),
            source: spec.source,
            alternative_of: spec.alternative_of,
        })
        .collect()
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn parses_systemctl_units() {
        let sample = "NetworkManager.service loaded active running Network Manager\nexample.service loaded failed failed Example Service\n";
        let units = parse_services(sample);
        assert_eq!(units.len(), 2);
        assert_eq!(units[0].name, "NetworkManager.service");
        assert_eq!(units[0].sub, "running");
        assert_eq!(units[1].active, "failed");
        assert_eq!(units[1].description, "Example Service");
    }

    #[test]
    fn rejects_unsafe_service_names() {
        for name in [
            "--now.service",
            "../foo.service",
            "sshd.socket",
            "a b.service",
        ] {
            assert!(valid_service(name).is_err());
        }
    }

    #[test]
    fn validates_firewalld_ports() {
        assert!(valid_firewalld_port("443/tcp").is_ok());
        assert!(valid_firewalld_port("8000-8010/udp").is_ok());
        for bad in [
            "0/tcp",
            "8080/icmp",
            "8010-8000/tcp",
            "80/tcp;sh",
            "80",
            "-p/tcp",
        ] {
            assert!(valid_firewalld_port(bad).is_err(), "expected err for {bad}");
        }
    }

    #[test]
    fn dependencies_list_is_unique_and_complete() {
        let deps = dependencies();
        let mut seen = std::collections::HashSet::new();
        for dep in &deps {
            assert!(seen.insert(dep.id), "duplicate dependency id: {}", dep.id);
            assert!(dep.binary.starts_with("/usr/bin/"));
        }
        assert!(seen.contains("pacman"));
        assert!(seen.contains("ufw"));
        assert!(seen.contains("firewalld"));
        assert!(seen.contains("yay"));
        assert!(seen.contains("paru"));
    }
}
