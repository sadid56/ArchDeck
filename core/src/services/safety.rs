use super::run;
use anyhow::{ensure, Context, Result};
use std::path::{Path, PathBuf};

pub fn lock_path() -> Result<PathBuf> {
    let raw = run("pacman-conf", &["DBPath"])?;
    let dir = Path::new(raw.trim());
    ensure!(dir.is_absolute(), "Invalid database location");
    Ok(dir.join("db.lck"))
}

pub const MIN_LOCK_AGE: u64 = 300;

const PACKAGE_MANAGERS: &[&str] = &[
    "pacman",
    "pacman-static",
    "yay",
    "paru",
    "pikaur",
    "makepkg",
    "pamac",
    "pamac-manager",
    "packagekitd",
    "octopi",
    "trizen",
];

pub fn package_manager_running() -> bool {
    let Ok(entries) = std::fs::read_dir("/proc") else {
        return false;
    };
    for entry in entries.flatten() {
        let name = entry.file_name();
        let Some(pid) = name.to_str() else {
            continue;
        };
        if !pid.bytes().all(|b| b.is_ascii_digit()) {
            continue;
        }
        if let Ok(comm) = std::fs::read_to_string(entry.path().join("comm")) {
            if PACKAGE_MANAGERS.contains(&comm.trim()) {
                return true;
            }
        }
    }
    false
}

pub fn stale_lock() -> bool {
    matches!(lock_review(), Ok(Some(review)) if review.age_seconds >= review.minimum_seconds)
        && !package_manager_running()
}

#[derive(serde::Serialize)]
pub struct LockReview {
    pub path: String,
    pub age_seconds: u64,
    pub minimum_seconds: u64,
    pub identity: String,
}
pub fn lock_review() -> Result<Option<LockReview>> {
    use std::os::unix::fs::MetadataExt;
    let path = lock_path()?;
    let meta = match path.symlink_metadata() {
        Ok(m) => m,
        Err(e) if e.kind() == std::io::ErrorKind::NotFound => return Ok(None),
        Err(e) => return Err(e.into()),
    };
    ensure!(
        meta.is_file() && meta.uid() == 0 && meta.nlink() == 1 && meta.mode() & 0o022 == 0,
        "Unexpected lock metadata"
    );
    let ctime = i128::from(meta.ctime()) * 1_000_000_000 + i128::from(meta.ctime_nsec());
    let modified = i128::from(meta.mtime()) * 1_000_000_000 + i128::from(meta.mtime_nsec());
    let now = std::time::SystemTime::now()
        .duration_since(std::time::UNIX_EPOCH)?
        .as_nanos() as i128;
    let age_seconds = ((now - ctime.max(modified)).max(0) / 1_000_000_000) as u64;
    Ok(Some(LockReview {
        path: path.to_str().context("Invalid lock path")?.into(),
        age_seconds,
        minimum_seconds: MIN_LOCK_AGE,
        identity: format!("{}:{}:{ctime}", meta.dev(), meta.ino()),
    }))
}

pub fn space(dir: &Path, minimum: u64) -> Result<()> {
    let output = run(
        "df",
        &["-Pk", "--", dir.to_str().context("Invalid directory")?],
    )?;
    let free = output
        .lines()
        .nth(1)
        .and_then(|row| row.split_whitespace().nth(3))
        .and_then(|n| n.parse::<u64>().ok())
        .context("Could not check available space")?
        .saturating_mul(1024);
    ensure!(
        free >= minimum,
        "Insufficient free space on {} ({} MiB free, {} MiB minimum)",
        dir.display(),
        free >> 20,
        minimum >> 20
    );
    Ok(())
}

pub fn upgrade_space() -> Result<()> {
    let root = run("pacman-conf", &["RootDir"])?;
    let cache = run("pacman-conf", &["CacheDir"])?;
    for raw in [
        root.trim(),
        cache.lines().next().context("No Pacman cache")?,
    ] {
        let path = Path::new(raw);
        ensure!(path.is_absolute(), "Invalid Pacman directory");
        space(
            path.ancestors()
                .find(|d| d.is_dir())
                .context("Unknown mount")?,
            512 << 20,
        )?;
    }
    Ok(())
}

pub fn protected(name: &str) -> bool {
    matches!(
        name,
        "base"
            | "pacman"
            | "archlinux-keyring"
            | "systemd"
            | "systemd-sysvcompat"
            | "glibc"
            | "filesystem"
            | "bash"
            | "coreutils"
            | "sudo"
            | "linux"
            | "linux-lts"
            | "linux-zen"
            | "linux-hardened"
            | "mkinitcpio"
            | "dracut"
            | "grub"
            | "networkmanager"
            | "openssh"
    )
}
pub fn check_removal(names: &[String]) -> Result<()> {
    for name in names {
        ensure!(!protected(name), "Protected system package: {name}");
    }
    // Ask Pacman for the entire recursive removal, including dependencies.
    let mut args = vec!["-Rs", "--print", "--print-format", "%n", "--"];
    args.extend(names.iter().map(String::as_str));
    let targets = run("pacman", &args)?;
    // Protect the actual running kernel even when a custom package supplies it.
    let release = run("uname", &["-r"])?;
    let modules = Path::new("/usr/lib/modules").join(release.trim());
    let running = std::fs::read_to_string(modules.join("pkgbase")).ok();
    let kernel = modules.join("vmlinuz");
    let owner = if kernel.is_file() {
        Some(run(
            "pacman",
            &[
                "-Qoq",
                "--",
                kernel.to_str().context("Invalid kernel path")?,
            ],
        )?)
    } else {
        None
    };
    ensure!(!targets.trim().is_empty(), "Empty removal plan");
    for item in targets.lines() {
        ensure!(
            !protected(item.trim())
                && ![running.as_deref(), owner.as_deref()]
                    .into_iter()
                    .flatten()
                    .any(|s| s.trim() == item.trim()),
            "Removal would include protected package: {item}"
        );
    }
    Ok(())
}

#[test]
fn protected_targets_are_rejected_before_launch() {
    for name in ["pacman", "linux", "sudo", "glibc", "systemd"] {
        assert!(check_removal(&[name.into()])
            .unwrap_err()
            .to_string()
            .contains("Protected"));
    }
    assert!(!protected("google-chrome"));
}
