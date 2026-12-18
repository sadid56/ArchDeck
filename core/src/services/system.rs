use super::{read, run, validate};
use anyhow::{bail, ensure, Context, Result};
use serde::{Deserialize, Serialize};
use std::path::Path;

use walkdir::WalkDir;

#[derive(Serialize)]
pub struct MaintenanceStats {
    pub cache_size: String,
    pub orphans_count: usize,
    pub journal_size: String,
    pub mirror_age_days: Option<u64>,
    pub db_locked: bool,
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
        handles
            .into_iter()
            .filter_map(|h| h.join().ok())
            .collect()
    });
    Ok(entries)
}

pub fn maintenance_stats() -> MaintenanceStats {
    let cache_size = run("pacman-conf", &["CacheDir"])
        .ok()
        .and_then(|c| c.lines().next().map(String::from))
        .and_then(|dir| run("du", &["-sh", "--", &dir]).ok())
        .and_then(|s| s.split_whitespace().next().map(String::from))
        .unwrap_or_else(|| "—".into());
    let orphans_count = orphans().map(|o| o.len()).unwrap_or(0);
    let journal_size = run("journalctl", &["--disk-usage"])
        .ok()
        .and_then(|raw| {
            raw.split_whitespace()
                .find(|w| w.ends_with('B') || w.ends_with('K') || w.ends_with('M') || w.ends_with('G') || w.ends_with('T'))
                .map(|s| s.trim_end_matches('.').to_string())
        })
        .unwrap_or_else(|| "—".into());
    let mirror_age_days = std::fs::metadata("/etc/pacman.d/mirrorlist")
        .ok()
        .and_then(|m| m.modified().ok())
        .and_then(|t| t.elapsed().ok())
        .map(|d| d.as_secs() / 86400);
    let db_locked = run("pacman-conf", &["DBPath"])
        .ok()
        .map(|p| Path::new(p.trim()).join("db.lck").exists())
        .unwrap_or(false);

    MaintenanceStats {
        cache_size,
        orphans_count,
        journal_size,
        mirror_age_days,
        db_locked,
    }
}

#[derive(Serialize)]
pub struct OverviewStats {
    pub cache_size: String,
    pub orphans_count: usize,
    pub failed_units: usize,
    pub kernel: String,
    pub uptime: String,
    pub mem_pct: u64,
    pub mem_label: String,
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

fn memory_usage() -> (u64, String) {
    let Ok(raw) = std::fs::read_to_string("/proc/meminfo") else {
        return (0, "—".into());
    };
    let mut total_kb = 0u64;
    let mut avail_kb = 0u64;
    for line in raw.lines() {
        if let Some(rest) = line.strip_prefix("MemTotal:") {
            total_kb = rest
                .split_whitespace()
                .next()
                .and_then(|v| v.parse().ok())
                .unwrap_or(0);
        } else if let Some(rest) = line.strip_prefix("MemAvailable:") {
            avail_kb = rest
                .split_whitespace()
                .next()
                .and_then(|v| v.parse().ok())
                .unwrap_or(0);
        }
    }
    if total_kb == 0 {
        return (0, "—".into());
    }
    let used_kb = total_kb.saturating_sub(avail_kb);
    let pct = (used_kb * 100) / total_kb;
    let used_gb = used_kb as f64 / 1_048_576.0;
    let total_gb = total_kb as f64 / 1_048_576.0;
    (pct, format!("{used_gb:.1} / {total_gb:.1} GiB"))
}

fn disk_usage() -> (u64, String) {
    let Ok(raw) = run("df", &["--output=pcent,avail", "-h", "/"]) else {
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
    let cache_size = run("pacman-conf", &["CacheDir"])
        .ok()
        .and_then(|c| c.lines().next().map(String::from))
        .and_then(|dir| run("du", &["-sh", "--", &dir]).ok())
        .and_then(|s| s.split_whitespace().next().map(String::from))
        .unwrap_or_else(|| "—".into());
    let orphans_count = orphans().map(|o| o.len()).unwrap_or(0);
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
    .map(|raw| raw.lines().filter(|s| !s.trim().is_empty()).count())
    .unwrap_or(0);
    let kernel = std::fs::read_to_string("/proc/sys/kernel/osrelease")
        .map(|s| s.trim().to_string())
        .unwrap_or_else(|_| "—".into());
    let uptime = format_uptime();
    let (mem_pct, mem_label) = memory_usage();
    let (disk_pct, disk_avail) = disk_usage();

    OverviewStats {
        cache_size,
        orphans_count,
        failed_units,
        kernel,
        uptime,
        mem_pct,
        mem_label,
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
    validate(path)?;
    ensure!(
        path.starts_with("/etc/") && (path.ends_with(".pacnew") || path.ends_with(".pacsave")),
        "Select a valid .pacnew or .pacsave file under /etc"
    );
    let base = path
        .strip_suffix(".pacnew")
        .or_else(|| path.strip_suffix(".pacsave"))
        .context("Invalid configuration file")?;
    Ok(base.to_string())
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
    title: String,
    link: String,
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

pub fn security_status() -> SecurityStatus {
    use std::os::unix::fs::MetadataExt;
    let ufw_enabled = std::fs::read_to_string("/etc/ufw/ufw.conf")
        .map(|raw| raw.lines().any(|l| l.trim() == "ENABLED=yes"))
        .unwrap_or(false);
    let firewalls = ["ufw", "firewalld", "nftables"]
        .iter()
        .map(|service| {
            let out = run(
                "systemctl",
                &["show", service, "--property=ActiveState,LoadState", "--value"],
            )
            .unwrap_or_default();
            let mut lines = out.lines();
            let mut active = lines.next().unwrap_or("unknown").trim().to_string();
            let load = lines.next().unwrap_or("unknown").trim().to_string();
            if *service == "ufw" && active != "active" && ufw_enabled {
                active = "active".into();
            }
            FirewallService {
                name: (*service).into(),
                active,
                load,
            }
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

pub fn firewall_details(name: &str) -> Result<FirewallDetails> {
    match name {
        "ufw" => {
            let mut rules = Vec::new();
            for (path, v6) in [
                ("/etc/ufw/user.rules", false),
                ("/etc/ufw/user6.rules", true),
            ] {
                if let Ok(raw) = std::fs::read_to_string(path) {
                    rules.extend(parse_ufw_rules(&raw, v6));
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
}
