//! Reusable event-driven desktop & in-app notification worker.
use crate::services::{run, system};
use anyhow::Result;
use serde::{Deserialize, Serialize};
use std::{
    collections::HashMap,
    path::Path,
    process::Command,
    sync::mpsc::{self, Receiver, Sender},
};
#[cfg(any(target_os = "linux", test))]
use std::time::SystemTime;
#[cfg(target_os = "linux")]
use std::sync::mpsc::RecvTimeoutError;
use tauri::AppHandle;

pub const CACHE_ALERT_BYTES: u64 = 5 * 1024 * 1024 * 1024; // 5 GiB
pub const JOURNAL_ALERT_BYTES: u64 = 1024 * 1024 * 1024; // 1 GiB
pub const DISK_WARN_PERCENT: u64 = 90;
pub const MIRROR_STALE_DAYS: u64 = 30;

fn default_true() -> bool {
    true
}

#[derive(Clone, Debug, Deserialize, Serialize, PartialEq, Eq)]
#[serde(rename_all = "camelCase", default)]
pub struct NotificationPrefs {
    #[serde(default = "default_true")]
    pub updates: bool,
    #[serde(default = "default_true")]
    pub arch_news: bool,
    #[serde(default = "default_true")]
    pub pacnew: bool,
    #[serde(default = "default_true")]
    pub cache_high: bool,
    #[serde(default = "default_true")]
    pub orphans: bool,
    #[serde(default = "default_true")]
    pub service_failed: bool,
    #[serde(default = "default_true")]
    pub db_locked: bool,
    #[serde(default = "default_true")]
    pub security_alert: bool,
    #[serde(default = "default_true")]
    pub reboot_required: bool,
    #[serde(default = "default_true")]
    pub low_disk_space: bool,
    #[serde(default = "default_true")]
    pub journal_high: bool,
    #[serde(default = "default_true")]
    pub mirror_stale: bool,
}

impl Default for NotificationPrefs {
    fn default() -> Self {
        Self {
            updates: true,
            arch_news: true,
            pacnew: true,
            cache_high: true,
            orphans: true,
            service_failed: true,
            db_locked: true,
            security_alert: true,
            reboot_required: true,
            low_disk_space: true,
            journal_high: true,
            mirror_stale: true,
        }
    }
}

impl NotificationPrefs {
    pub fn is_enabled(&self, kind: NoticeKind) -> bool {
        match kind {
            NoticeKind::Updates => self.updates,
            NoticeKind::ArchNews => self.arch_news,
            NoticeKind::PacnewConflict => self.pacnew,
            NoticeKind::CacheHigh => self.cache_high,
            NoticeKind::Orphans => self.orphans,
            NoticeKind::ServiceFailed => self.service_failed,
            NoticeKind::DbLocked => self.db_locked,
            NoticeKind::SecurityAlert => self.security_alert,
            NoticeKind::RebootRequired => self.reboot_required,
            NoticeKind::LowDiskSpace => self.low_disk_space,
            NoticeKind::JournalHigh => self.journal_high,
            NoticeKind::MirrorStale => self.mirror_stale,
            NoticeKind::Custom => true,
        }
    }
}

#[derive(Clone, Copy, Debug, PartialEq, Eq, Hash, Deserialize, Serialize)]
#[serde(rename_all = "kebab-case")]
pub enum NoticeKind {
    Updates,
    ArchNews,
    PacnewConflict,
    CacheHigh,
    Orphans,
    ServiceFailed,
    DbLocked,
    SecurityAlert,
    RebootRequired,
    LowDiskSpace,
    JournalHigh,
    MirrorStale,
    Custom,
}

#[derive(Clone, Copy, Debug, PartialEq, Eq, Serialize)]
#[serde(rename_all = "lowercase")]
pub enum Urgency {
    Low,
    Normal,
    Critical,
}

impl Urgency {
    fn as_flag(self) -> &'static str {
        match self {
            Self::Low => "low",
            Self::Normal => "normal",
            Self::Critical => "critical",
        }
    }
}

#[derive(Clone, Debug, PartialEq, Eq, Serialize)]
#[serde(rename_all = "camelCase")]
pub struct Notice {
    pub kind: NoticeKind,
    /// Deduplication key; repeated notices with the same key are suppressed until cleared.
    pub key: String,
    pub title: String,
    pub body: String,
    pub route: Option<String>,
    pub action_label: String,
    pub urgency: Urgency,
}

impl Notice {
    pub fn updates(count: usize) -> Self {
        let body = if count == 1 {
            "1 system update available".to_string()
        } else {
            format!("{count} system updates available")
        };
        Self {
            kind: NoticeKind::Updates,
            key: count.to_string(),
            title: "ArchDeck".into(),
            body,
            route: Some("/updates".into()),
            action_label: "Open Updates".into(),
            urgency: Urgency::Normal,
        }
    }

    pub fn arch_news(title: &str, link: &str) -> Self {
        Self {
            kind: NoticeKind::ArchNews,
            key: link.to_string(),
            title: "Arch Linux News".into(),
            body: title.to_string(),
            route: Some("/updates".into()),
            action_label: "Read News".into(),
            urgency: Urgency::Normal,
        }
    }

    pub fn pacnew(count: usize) -> Self {
        let body = if count == 1 {
            "1 .pacnew/.pacsave config file needs review".to_string()
        } else {
            format!("{count} .pacnew/.pacsave config files need review")
        };
        Self {
            kind: NoticeKind::PacnewConflict,
            key: count.to_string(),
            title: "Config Merge Needed".into(),
            body,
            route: Some("/configuration".into()),
            action_label: "Review Configs".into(),
            urgency: Urgency::Normal,
        }
    }

    pub fn cache_high(bytes: u64) -> Self {
        let gib = bytes as f64 / (1024.0 * 1024.0 * 1024.0);
        let key = format!("{:.1}", gib);
        Self {
            kind: NoticeKind::CacheHigh,
            key,
            title: "Package Cache High".into(),
            body: format!("Pacman cache is {gib:.2} GiB (over 1 GiB)."),
            route: Some("/maintenance".into()),
            action_label: "Open Maintenance".into(),
            urgency: Urgency::Normal,
        }
    }

    pub fn orphans(count: usize) -> Self {
        let body = if count == 1 {
            "1 orphan package can be reviewed for removal.".to_string()
        } else {
            format!("{count} orphan packages accumulated.")
        };
        Self {
            kind: NoticeKind::Orphans,
            key: count.to_string(),
            title: "Orphan Packages".into(),
            body,
            route: Some("/maintenance".into()),
            action_label: "Review Orphans".into(),
            urgency: Urgency::Low,
        }
    }

    pub fn service_failed(failed_units: &[String]) -> Self {
        let mut sorted = failed_units.to_vec();
        sorted.sort();
        let body = if sorted.len() == 1 {
            format!("{} failed.", sorted[0])
        } else {
            format!("{} services failed (e.g. {}).", sorted.len(), sorted[0])
        };
        Self {
            kind: NoticeKind::ServiceFailed,
            key: sorted.join(","),
            title: "Service Failure".into(),
            body,
            route: Some("/services".into()),
            action_label: "Inspect Services".into(),
            urgency: Urgency::Critical,
        }
    }

    pub fn db_locked() -> Self {
        Self {
            kind: NoticeKind::DbLocked,
            key: "locked".into(),
            title: "Pacman Database Locked".into(),
            body: "Pacman database lock detected. Check for active or crashed transactions.".into(),
            route: Some("/maintenance".into()),
            action_label: "Open Maintenance".into(),
            urgency: Urgency::Critical,
        }
    }

    pub fn security_alert(summary: String, key: String) -> Self {
        Self {
            kind: NoticeKind::SecurityAlert,
            key,
            title: "Security Alert".into(),
            body: summary,
            route: Some("/security".into()),
            action_label: "Open Security".into(),
            urgency: Urgency::Critical,
        }
    }

    pub fn custom(title: String, body: String, route: Option<String>) -> Self {
        Self {
            kind: NoticeKind::Custom,
            key: format!("{title}:{body}"),
            title,
            body,
            route,
            action_label: "Open ArchDeck".into(),
            urgency: Urgency::Normal,
        }
    }

    pub fn reboot_required(kernel: &str) -> Self {
        Self {
            kind: NoticeKind::RebootRequired,
            key: kernel.to_string(),
            title: "Reboot Required".into(),
            body: format!(
                "Modules for running kernel {kernel} were replaced by an upgrade. Reboot when ready."
            ),
            route: Some("/".into()),
            action_label: "Open Overview".into(),
            urgency: Urgency::Critical,
        }
    }

    pub fn low_disk_space(mounts: &[(String, u64)]) -> Self {
        let mut sorted = mounts.to_vec();
        sorted.sort();
        let max_pct = sorted.iter().map(|(_, p)| *p).max().unwrap_or(0);
        let summary = sorted
            .iter()
            .map(|(m, p)| format!("{m} ({p}%)"))
            .collect::<Vec<_>>()
            .join(", ");
        Self {
            kind: NoticeKind::LowDiskSpace,
            key: summary.clone(),
            title: "Low Disk Space".into(),
            body: format!("High disk usage on {summary}."),
            route: Some("/maintenance".into()),
            action_label: "Open Maintenance".into(),
            urgency: if max_pct >= 95 {
                Urgency::Critical
            } else {
                Urgency::Normal
            },
        }
    }

    pub fn journal_high(bytes: u64) -> Self {
        let gib = bytes as f64 / JOURNAL_ALERT_BYTES as f64;
        Self {
            kind: NoticeKind::JournalHigh,
            key: format!("{gib:.1}"),
            title: "System Journal Large".into(),
            body: format!("Journal logs use {gib:.2} GiB (over 1 GiB)."),
            route: Some("/maintenance".into()),
            action_label: "Open Maintenance".into(),
            urgency: Urgency::Low,
        }
    }

    pub fn mirror_stale(days: u64) -> Self {
        Self {
            kind: NoticeKind::MirrorStale,
            key: (days / 30).to_string(),
            title: "Mirrorlist Outdated".into(),
            body: format!("Pacman mirrorlist is {days} days old. Consider ranking mirrors."),
            route: Some("/maintenance".into()),
            action_label: "Open Maintenance".into(),
            urgency: Urgency::Low,
        }
    }
}

enum Msg {
    Notify(Notice),
    Clear(NoticeKind),
    SetPrefs(NotificationPrefs),
    ScanSystem,
    CheckNews,
}

#[cfg(any(target_os = "linux", test))]
#[derive(Clone, Debug, Default, PartialEq, Eq)]
struct WatchSnapshot {
    db_locked: bool,
    pacman_log: Option<(u64, Option<SystemTime>)>,
    etc_mtime: Option<SystemTime>,
    mirrorlist_mtime: Option<SystemTime>,
    systemd_units_mtime: Option<SystemTime>,
}

#[cfg(target_os = "linux")]
fn file_stamp(path: &str) -> Option<(u64, Option<SystemTime>)> {
    let meta = std::fs::metadata(path).ok()?;
    Some((meta.len(), meta.modified().ok()))
}

#[cfg(target_os = "linux")]
fn dir_mtime(path: &str) -> Option<SystemTime> {
    std::fs::metadata(path).ok()?.modified().ok()
}

#[cfg(target_os = "linux")]
fn capture_watch_snapshot() -> WatchSnapshot {
    WatchSnapshot {
        db_locked: Path::new("/var/lib/pacman/db.lck").exists(),
        pacman_log: file_stamp("/var/log/pacman.log"),
        etc_mtime: dir_mtime("/etc"),
        mirrorlist_mtime: dir_mtime("/etc/pacman.d/mirrorlist"),
        systemd_units_mtime: dir_mtime("/run/systemd/units"),
    }
}

#[derive(Clone)]
pub struct Notifier {
    sender: Sender<Msg>,
    watch_tx: Sender<u64>,
}

impl Notifier {
    pub fn start(app: &AppHandle) -> Result<Self> {
        let (sender, receiver) = mpsc::channel();
        let (watch_tx, watch_rx) = mpsc::channel();
        let handle = app.clone();
        std::thread::Builder::new()
            .name("archdeck-notifier".into())
            .spawn(move || worker(handle, receiver))?;
        let scan_sender = sender.clone();
        #[cfg(target_os = "linux")]
        std::thread::Builder::new()
            .name("archdeck-os-watcher".into())
            .spawn(move || os_watcher(scan_sender, watch_rx))?;
        #[cfg(not(target_os = "linux"))]
        {
            let _ = (scan_sender, watch_rx);
        }
        Ok(Self { sender, watch_tx })
    }

    pub fn set_watch_interval(&self, seconds: u64) {
        let _ = self.watch_tx.send(seconds);
    }

    pub fn send(&self, notice: Notice) {
        let _ = self.sender.send(Msg::Notify(notice));
    }

    pub fn clear(&self, kind: NoticeKind) {
        let _ = self.sender.send(Msg::Clear(kind));
    }

    pub fn set_prefs(&self, prefs: NotificationPrefs) {
        let _ = self.sender.send(Msg::SetPrefs(prefs));
    }

    pub fn scan_system(&self) {
        let _ = self.sender.send(Msg::ScanSystem);
    }

    pub fn check_news(&self) {
        let _ = self.sender.send(Msg::CheckNews);
    }
}

fn should_send(last_sent: &mut HashMap<NoticeKind, String>, notice: &Notice) -> bool {
    if notice.kind == NoticeKind::Custom {
        return true;
    }
    if last_sent.get(&notice.kind) == Some(&notice.key) {
        return false;
    }
    last_sent.insert(notice.kind, notice.key.clone());
    true
}

fn parse_df_low_space(df_output: &str, threshold_pct: u64) -> Vec<(String, u64)> {
    let mut seen = std::collections::HashSet::new();
    let mut alerts = Vec::new();
    for line in df_output.lines().skip(1) {
        let cols: Vec<&str> = line.split_whitespace().collect();
        if cols.len() < 6 {
            continue;
        }
        let mount = cols[5];
        if !seen.insert(mount) {
            continue;
        }
        if let Some(pct) = cols[4]
            .strip_suffix('%')
            .and_then(|s| s.parse::<u64>().ok())
        {
            if pct >= threshold_pct {
                alerts.push((mount.to_string(), pct));
            }
        }
    }
    alerts
}

fn dispatch(app: &AppHandle, notice: Notice) {
    let handle = app.clone();
    let _ = std::thread::Builder::new()
        .name("notify-send".into())
        .spawn(move || {
            let mut cmd = Command::new("/usr/bin/notify-send");
            cmd.args([
                "--app-name=ArchDeck",
                "--icon=archdeck",
                &format!("--urgency={}", notice.urgency.as_flag()),
            ]);
            if notice.route.is_some() {
                cmd.arg(format!("--action=default={}", notice.action_label));
            }
            cmd.args([&notice.title, &notice.body]);
            match cmd.output() {
                Ok(output) if output.status.success() => {
                    let action = String::from_utf8_lossy(&output.stdout);
                    if action.trim() == "default" {
                        if let Some(route) = notice.route {
                            crate::restore_to(&handle, Some(&route));
                        }
                    }
                }
                Ok(output) => {
                    eprintln!(
                        "Desktop notification failed ({}): {}",
                        output.status,
                        String::from_utf8_lossy(&output.stderr).trim()
                    );
                }
                Err(err) => eprintln!("Desktop notification unavailable: {err}"),
            }
        });
}

fn evaluate_system(
    last_sent: &mut HashMap<NoticeKind, String>,
    prefs: &NotificationPrefs,
    app: &AppHandle,
) {
    let mut emit_or_clear = |kind: NoticeKind, maybe: Option<Notice>| match maybe {
        Some(notice) => {
            if !prefs.is_enabled(kind) {
                return;
            }
            if should_send(last_sent, &notice) {
                dispatch(app, notice);
            }
        }
        None => {
            last_sent.remove(&kind);
        }
    };

    // 1. Pacman database lock (only notify when stale and no package manager is running)
    if prefs.is_enabled(NoticeKind::DbLocked) {
        let db_lock = crate::services::safety::stale_lock();
        emit_or_clear(NoticeKind::DbLocked, db_lock.then(Notice::db_locked));
    }

    // 2. .pacnew / .pacsave conflicts
    if prefs.is_enabled(NoticeKind::PacnewConflict) {
        let (configs, _) = system::config_files();
        emit_or_clear(
            NoticeKind::PacnewConflict,
            (!configs.is_empty()).then(|| Notice::pacnew(configs.len())),
        );
    }

    // 3. Cache > 5 GiB
    if prefs.is_enabled(NoticeKind::CacheHigh) {
        let cache_bytes = system::cache_bytes();
        emit_or_clear(
            NoticeKind::CacheHigh,
            cache_bytes
                .filter(|&b| b > CACHE_ALERT_BYTES)
                .map(Notice::cache_high),
        );
    }

    // 4. Orphan packages
    if prefs.is_enabled(NoticeKind::Orphans) {
        let orphan_count = system::orphans().map(|o| o.len()).unwrap_or(0);
        emit_or_clear(
            NoticeKind::Orphans,
            (orphan_count > 0).then(|| Notice::orphans(orphan_count)),
        );
    }

    // 5. Failed systemd services
    if prefs.is_enabled(NoticeKind::ServiceFailed) {
        let failed_units: Vec<String> = system::services()
            .unwrap_or_default()
            .into_iter()
            .filter(|u| u.active == "failed")
            .map(|u| u.name)
            .collect();
        emit_or_clear(
            NoticeKind::ServiceFailed,
            (!failed_units.is_empty()).then(|| Notice::service_failed(&failed_units)),
        );
    }

    // 6. Security alerts (bad critical file permissions or arch-audit findings)
    if prefs.is_enabled(NoticeKind::SecurityAlert) {
        let sec = system::security_status();
        let bad_perms: Vec<String> = sec
            .permissions
            .into_iter()
            .filter(|p| !p.ok)
            .map(|p| p.path)
            .collect();
        let audit_lines: Vec<String> = if sec.arch_audit_installed {
            system::arch_audit()
                .unwrap_or_default()
                .lines()
                .map(str::trim)
                .filter(|l| !l.is_empty())
                .map(String::from)
                .collect()
        } else {
            Vec::new()
        };
        let sec_notice = if !bad_perms.is_empty() || !audit_lines.is_empty() {
            let mut parts = Vec::new();
            if !bad_perms.is_empty() {
                parts.push(format!("{} permission issue(s)", bad_perms.len()));
            }
            if !audit_lines.is_empty() {
                parts.push(format!("{} vulnerable package(s)", audit_lines.len()));
            }
            let key = format!("p:{}|a:{}", bad_perms.join(","), audit_lines.len());
            Some(Notice::security_alert(parts.join(" · "), key))
        } else {
            None
        };
        emit_or_clear(NoticeKind::SecurityAlert, sec_notice);
    }

    // 7. Reboot required after kernel upgrade
    if prefs.is_enabled(NoticeKind::RebootRequired) {
        let reboot_notice = run("uname", &["-r"]).ok().and_then(|raw| {
            let rel = raw.trim();
            let modules_root = Path::new("/usr/lib/modules");
            if rel.is_empty() || !modules_root.exists() {
                return None;
            }
            (!modules_root.join(rel).exists()).then(|| Notice::reboot_required(rel))
        });
        emit_or_clear(NoticeKind::RebootRequired, reboot_notice);
    }

    // 8. Low disk space on / or /boot (>= 90%)
    if prefs.is_enabled(NoticeKind::LowDiskSpace) {
        let low_mounts = run("df", &["-P", "/", "/boot"])
            .ok()
            .map(|raw| parse_df_low_space(&raw, DISK_WARN_PERCENT))
            .unwrap_or_default();
        emit_or_clear(
            NoticeKind::LowDiskSpace,
            (!low_mounts.is_empty()).then(|| Notice::low_disk_space(&low_mounts)),
        );
    }

    // 9. Journal storage > 1 GiB
    if prefs.is_enabled(NoticeKind::JournalHigh) {
        let journal_bytes = system::journal_bytes();
        emit_or_clear(
            NoticeKind::JournalHigh,
            journal_bytes
                .filter(|&b| b > JOURNAL_ALERT_BYTES)
                .map(Notice::journal_high),
        );
    }

    // 10. Stale mirrorlist (> 30 days)
    if prefs.is_enabled(NoticeKind::MirrorStale) {
        let mirror_age = system::mirror_status().1;
        emit_or_clear(
            NoticeKind::MirrorStale,
            mirror_age
                .filter(|&days| days > MIRROR_STALE_DAYS)
                .map(Notice::mirror_stale),
        );
    }
}

#[derive(Clone, Debug, Default, Deserialize, Serialize)]
struct NotifierState {
    last_news_link: Option<String>,
    #[serde(default)]
    last_sent: HashMap<NoticeKind, String>,
}

fn state_path() -> Option<std::path::PathBuf> {
    dirs::data_local_dir().map(|dir| dir.join("archdeck").join("notifier-state.json"))
}

fn load_state(path: &Path) -> NotifierState {
    std::fs::read_to_string(path)
        .ok()
        .and_then(|raw| serde_json::from_str(&raw).ok())
        .unwrap_or_default()
}

fn save_state(path: &Path, state: &NotifierState) {
    let Some(parent) = path.parent() else {
        return;
    };
    if std::fs::create_dir_all(parent).is_err() {
        return;
    }
    if let Ok(json) = serde_json::to_vec_pretty(state) {
        let _ = std::fs::write(path, json);
    }
}

fn persist_last_sent(last_sent: &HashMap<NoticeKind, String>) {
    if let Some(path) = state_path() {
        let last_news_link = last_sent.get(&NoticeKind::ArchNews).cloned();
        save_state(
            &path,
            &NotifierState {
                last_news_link,
                last_sent: last_sent.clone(),
            },
        );
    }
}

fn check_arch_news(
    last_sent: &mut HashMap<NoticeKind, String>,
    prefs: &NotificationPrefs,
    app: &AppHandle,
) {
    if !prefs.is_enabled(NoticeKind::ArchNews) {
        return;
    }
    if let Ok(items) = system::news() {
        if let Some(latest) = items.first() {
            let notice = Notice::arch_news(&latest.title, &latest.link);
            if should_send(last_sent, &notice) {
                persist_last_sent(last_sent);
                dispatch(app, notice);
            }
        }
    }
}

#[cfg(target_os = "linux")]
fn os_watcher(scan_tx: Sender<Msg>, rx: Receiver<u64>) {
    use std::time::Duration;
    let mut interval_secs: u64 = 30;
    let mut prev = capture_watch_snapshot();
    loop {
        let next_interval = if interval_secs == 0 {
            match rx.recv() {
                Ok(secs) => Some(secs),
                Err(_) => return,
            }
        } else {
            match rx.recv_timeout(Duration::from_secs(interval_secs)) {
                Ok(secs) => Some(secs),
                Err(RecvTimeoutError::Timeout) => None,
                Err(RecvTimeoutError::Disconnected) => return,
            }
        };
        if let Some(secs) = next_interval {
            interval_secs = secs;
            prev = capture_watch_snapshot();
            continue;
        }
        let current = capture_watch_snapshot();
        if current != prev {
            prev = current;
            if scan_tx.send(Msg::ScanSystem).is_err() {
                return;
            }
        }
    }
}

fn worker(app: AppHandle, rx: Receiver<Msg>) {
    let initial = state_path().map(|p| load_state(&p)).unwrap_or_default();
    let mut last_sent: HashMap<NoticeKind, String> = initial.last_sent;
    if let Some(link) = initial.last_news_link {
        last_sent.entry(NoticeKind::ArchNews).or_insert(link);
    }
    let mut prefs = NotificationPrefs::default();
    use std::time::{Duration, Instant};
    // Coalesce bursts, retaining a trailing scan for the last transaction.
    let mut next_scan = Instant::now();
    let mut pending = false;
    loop {
        let msg = if pending {
            let delay = next_scan.saturating_duration_since(Instant::now());
            if delay.is_zero() {
                Msg::ScanSystem
            } else {
                match rx.recv_timeout(delay) {
                    Ok(msg) => msg,
                    Err(mpsc::RecvTimeoutError::Timeout) => Msg::ScanSystem,
                    Err(mpsc::RecvTimeoutError::Disconnected) => break,
                }
            }
        } else {
            let Ok(msg) = rx.recv() else { break };
            msg
        };
        match msg {
            Msg::Notify(notice) => {
                if prefs.is_enabled(notice.kind) && should_send(&mut last_sent, &notice) {
                    persist_last_sent(&last_sent);
                    dispatch(&app, notice);
                }
            }
            Msg::Clear(kind) => {
                if last_sent.remove(&kind).is_some() {
                    persist_last_sent(&last_sent);
                }
            }
            Msg::SetPrefs(next) => {
                prefs = next;
            }
            Msg::ScanSystem if Instant::now() < next_scan => pending = true,
            Msg::ScanSystem => {
                pending = false;
                let before = last_sent.clone();
                evaluate_system(&mut last_sent, &prefs, &app);
                if last_sent != before {
                    persist_last_sent(&last_sent);
                }
                next_scan = Instant::now() + Duration::from_secs(30);
            }
            Msg::CheckNews => check_arch_news(&mut last_sent, &prefs, &app),
        }
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn watch_snapshot_detects_state_changes() {
        let base = WatchSnapshot::default();
        let mut changed = base.clone();
        assert_eq!(base, changed);
        changed.db_locked = true;
        assert_ne!(base, changed);
    }

    #[test]
    fn notification_prefs_default_on_and_filter_kinds() {
        let mut prefs = NotificationPrefs::default();
        assert!(prefs.is_enabled(NoticeKind::Updates));
        assert!(prefs.is_enabled(NoticeKind::Orphans));
        prefs.orphans = false;
        assert!(!prefs.is_enabled(NoticeKind::Orphans));
        assert!(prefs.is_enabled(NoticeKind::Custom));
        let partial: NotificationPrefs = serde_json::from_str(r#"{"orphans":false}"#).unwrap();
        assert!(!partial.orphans);
        assert!(partial.db_locked);
    }

    #[test]
    fn dedup_suppresses_same_key_and_allows_after_clear() {
        let mut state = HashMap::new();
        let n1 = Notice::updates(3);
        assert!(should_send(&mut state, &n1));
        assert!(!should_send(&mut state, &n1));
        let n2 = Notice::updates(5);
        assert!(should_send(&mut state, &n2));
        state.remove(&NoticeKind::Updates);
        assert!(should_send(&mut state, &n2));
    }

    #[test]
    fn custom_notices_are_not_suppressed() {
        let mut state = HashMap::new();
        let custom = Notice::custom("Test".into(), "Body".into(), None);
        assert!(should_send(&mut state, &custom));
        assert!(should_send(&mut state, &custom));
    }

    #[test]
    fn service_failed_key_is_order_independent() {
        let a = Notice::service_failed(&["b.service".into(), "a.service".into()]);
        let b = Notice::service_failed(&["a.service".into(), "b.service".into()]);
        assert_eq!(a.key, b.key);
        assert_eq!(a.urgency, Urgency::Critical);
    }

    #[test]
    fn parses_df_low_space_and_dedups_mounts() {
        let sample = "\
Filesystem     1024-blocks     Used Available Capacity Mounted on
/dev/nvme0n1p2   100000000 92000000   8000000      92% /
/dev/nvme0n1p2   100000000 92000000   8000000      92% /
/dev/nvme0n1p1      524288   400000    124288      76% /boot
";
        let alerts = parse_df_low_space(sample, DISK_WARN_PERCENT);
        assert_eq!(alerts, vec![("/".to_string(), 92)]);
        assert_eq!(Notice::low_disk_space(&alerts).urgency, Urgency::Normal);
        assert_eq!(
            Notice::low_disk_space(&[("/boot".into(), 97)]).urgency,
            Urgency::Critical
        );
    }

    #[test]
    fn notifier_state_persists_last_news_link() {
        let dir = tempfile::tempdir().unwrap();
        let path = dir.path().join("notifier-state.json");
        assert_eq!(load_state(&path).last_news_link, None);
        save_state(
            &path,
            &NotifierState {
                last_news_link: Some("https://archlinux.org/news/example/".into()),
                last_sent: HashMap::new(),
            },
        );
        assert_eq!(
            load_state(&path).last_news_link.as_deref(),
            Some("https://archlinux.org/news/example/")
        );
    }
}
