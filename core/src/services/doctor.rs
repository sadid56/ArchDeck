use super::{run, system, validate};
use anyhow::{bail, ensure, Context, Result};
use serde::Serialize;
use std::{
    fs,
    path::Path,
    process::{Command, Stdio},
};

#[derive(Serialize, Debug, PartialEq)]
#[serde(rename_all = "lowercase")]
pub enum Level {
    Critical,
    Warning,
    Info,
    Passed,
    Unknown,
    Unsupported,
}
use Level::*;

#[derive(Serialize, Debug)]
pub struct Finding {
    level: Level,
    summary: String,
    details: String,
}
fn result(level: Level, summary: impl Into<String>, details: impl Into<String>) -> Finding {
    Finding {
        level,
        summary: summary.into(),
        details: details.into(),
    }
}
fn lines(raw: String, empty: &str, label: &str, level: Level) -> Finding {
    let count = raw.lines().filter(|s| !s.trim().is_empty()).count();
    if count == 0 {
        return result(Passed, empty, "");
    }
    result(level, format!("{label} · {count}"), raw)
}

fn capacity(raw: &str, metric: &str) -> Result<Finding> {
    let mut rows = raw.lines().skip(1);
    let row = rows.next().context("No filesystem usage returned")?;
    let value = row
        .split_whitespace()
        .next()
        .and_then(|s| s.strip_suffix('%'))
        .context("Usage unavailable for this filesystem")?
        .parse::<u64>()?;
    let level = match value {
        100.. => Critical,
        90.. => Warning,
        _ => Passed,
    };
    Ok(result(
        level,
        format!("{value}% of root {metric} in use"),
        raw,
    ))
}

fn kernel() -> Result<Finding> {
    let current = run("uname", &["-r"])?;
    let current = current.trim();
    validate(current)?;
    let mut installed = Vec::new();
    for item in fs::read_dir("/usr/lib/modules")? {
        let entry = item?;
        if entry.path().join("pkgbase").try_exists()? {
            installed.push(entry.file_name().to_string_lossy().into_owned());
        }
    }
    installed.sort();
    ensure!(
        !installed.is_empty(),
        "No packaged kernel metadata found in /usr/lib/modules"
    );
    let present = installed.iter().any(|s| s == current);
    Ok(result(
        if present { Passed } else { Warning },
        if present {
            format!("Running kernel {current} has a matching module tree")
        } else {
            format!("No packaged modules found for running kernel {current}")
        },
        format!("Installed module trees\n{}", installed.join("\n")),
    ))
}

fn failed() -> Result<String> {
    run(
        "systemctl",
        &[
            "list-units",
            "--state=failed",
            "--plain",
            "--no-legend",
            "--no-pager",
            "--full",
        ],
    )
}
pub fn failed_service(id: &str) -> Result<()> {
    validate(id)?;
    ensure!(
        !id.contains('/')
            && id.ends_with(".service")
            && failed()?
                .lines()
                .any(|s| s.split_whitespace().next() == Some(id)),
        "Select a service that is currently failed"
    );
    Ok(())
}

fn verify(bin: &str, args: &[&str], success: &str, problem: &str) -> Result<Finding> {
    let out = Command::new("/usr/bin/timeout")
        .args(["-k", "3", "120"])
        .arg(format!("/usr/bin/{bin}"))
        .args(args)
        .env("LC_ALL", "C")
        .stdin(Stdio::null())
        .output()?;
    let report = format!(
        "{}\n{}",
        String::from_utf8_lossy(&out.stderr),
        String::from_utf8_lossy(&out.stdout)
    );
    let details = report.trim().chars().take(32000).collect::<String>();
    if out.status.success() && out.stderr.is_empty() {
        return Ok(result(Passed, success, details));
    }
    if out.status.code() == Some(1) && !details.is_empty() && !details.contains("Permission denied")
    {
        return Ok(result(Warning, problem, details));
    }
    Ok(result(
        Unknown,
        format!("{bin} could not complete verification ({})", out.status),
        details,
    ))
}

fn snapshots() -> Result<Finding> {
    let raw = run(
        "snapper",
        &["-c", "root", "list", "--columns", "number,date,description"],
    )?;
    let count = raw
        .lines()
        .filter(|s| {
            s.split('|').next().is_some_and(|n| {
                n.trim()
                    .trim_end_matches(['*', '+', '-'])
                    .parse::<u64>()
                    .is_ok_and(|n| n > 0)
            })
        })
        .count();
    ensure!(raw.contains('|'), "Unexpected Snapper output");
    Ok(result(
        if count == 0 { Warning } else { Info },
        format!("Root snapshots · {count}"),
        raw,
    ))
}

fn permissions() -> Result<Finding> {
    use std::os::unix::fs::MetadataExt;
    let mut problems = Vec::new();
    for path in [
        "/etc/passwd",
        "/etc/group",
        "/etc/shadow",
        "/etc/pacman.conf",
        "/etc/fstab",
    ] {
        let metadata = fs::metadata(path).with_context(|| format!("Cannot inspect {path}"))?;
        if metadata.uid() != 0
            || metadata.mode() & 0o022 != 0
            || (path == "/etc/shadow" && metadata.mode() & 0o004 != 0)
        {
            problems.push(format!(
                "{path} · owner UID {} · mode {:04o}",
                metadata.uid(),
                metadata.mode() & 0o7777
            ));
        }
    }
    Ok(lines(
        problems.join("\n"),
        "Selected system files passed basic permission checks",
        "Review file permissions",
        Warning,
    ))
}
fn boot_messages() -> Result<Finding> {
    let raw = run(
        "journalctl",
        &[
            "--boot",
            "--dmesg",
            "--priority=warning",
            "--lines=500",
            "--no-pager",
            "--output=short-iso",
        ],
    )?;
    let errors = raw
        .lines()
        .filter(|line| {
            let text = line.to_ascii_lowercase();
            [
                "firmware",
                "initramfs",
                "microcode",
                "module verification",
                "vfs:",
            ]
            .iter()
            .any(|s| text.contains(s))
        })
        .collect::<Vec<_>>();
    if errors.is_empty() {
        return Ok(result(Info, "No matching kernel warnings visible", ""));
    }
    Ok(result(
        Warning,
        "Inspect kernel and firmware warnings",
        errors.join("\n"),
    ))
}
fn package_log() -> Result<String> {
    let path = run("pacman-conf", &["LogFile"])?;
    ensure!(
        Path::new(path.trim()).is_absolute(),
        "Invalid Pacman log path"
    );
    run("tail", &["-n", "10000", "--", path.trim()])
}
fn interrupted(log: &str) -> Finding {
    let last = log.lines().rev().find(|s| {
        s.ends_with("[ALPM] transaction started") || s.ends_with("[ALPM] transaction completed")
    });
    match last {
        Some(line) if line.ends_with("started") => result(
            Warning,
            "Latest logged transaction has no completion record",
            line,
        ),
        Some(line) => result(Passed, "Latest logged transaction completed", line),
        None => result(Unknown, "No recent transaction boundary found", ""),
    }
}
fn probe(kind: &str) -> Result<Finding> {
    let optional = match kind {
        "dkms" => Some("dkms"),
        "snapshots" => Some("snapper"),
        "rebuild" => Some("checkrebuild"),
        "audit" => Some("arch-audit"),
        _ => None,
    };
    if let Some(bin) = optional {
        if !Path::new("/usr/bin").join(bin).try_exists()? {
            let package = if bin == "checkrebuild" {
                "rebuild-detector"
            } else {
                bin
            };
            return Ok(result(
                Unsupported,
                format!("{package} is not installed"),
                "",
            ));
        }
    }
    Ok(match kind {
        "permissions" => permissions()?,
        "boot" => boot_messages()?,
        "transaction" => interrupted(&package_log()?),
        "database" => verify(
            "pacman",
            &["-Dk"],
            "Local database and dependency check passed",
            "Pacman reported a database or dependency problem",
        )?,
        "files" => verify(
            "pacman",
            &["-Qkq"],
            "Pacman found no missing package files",
            "Review missing or inaccessible package files",
        )?,
        "mounts" => verify(
            "findmnt",
            &["--verify", "--verbose"],
            "Filesystem table passed verification",
            "Review filesystem table diagnostics",
        )?,
        "cache" => {
            let cache = run("pacman-conf", &["CacheDir"])?;
            let dir = cache.lines().next().context("No cache directory")?;
            let size = run("du", &["-sh", "--", dir])?;
            result(
                Info,
                size.split_whitespace()
                    .next()
                    .context("Cache size unavailable")?,
                dir,
            )
        }
        "journal-size" => result(Info, run("journalctl", &["--disk-usage"])?.trim(), ""),
        "headers" => {
            let mut missing = vec![];
            let mut count = 0;
            for entry in fs::read_dir("/usr/lib/modules")? {
                let path = entry?.path();
                if path.join("pkgbase").try_exists()? {
                    count += 1;
                    if !path.join("build/Makefile").try_exists()? {
                        missing.push(path.display().to_string())
                    }
                }
            }
            ensure!(count > 0, "No packaged kernels found");
            lines(
                missing.join("\n"),
                "Headers present for packaged kernels",
                "Module trees without build headers",
                if Path::new("/usr/bin/dkms").exists() {
                    Warning
                } else {
                    Info
                },
            )
        }
        "links" => {
            let mut broken = vec![];
            let mut skipped = 0;
            for entry in walkdir::WalkDir::new("/usr/bin")
                .max_depth(1)
                .into_iter()
                .chain(walkdir::WalkDir::new("/usr/lib").max_depth(1))
            {
                match entry {
                    Ok(item) if item.file_type().is_symlink() => match item.path().try_exists() {
                        Ok(false) => broken.push(item.path().display().to_string()),
                        Err(_) => skipped += 1,
                        _ => {}
                    },
                    Err(_) => skipped += 1,
                    _ => {}
                }
            }
            ensure!(skipped == 0, "Could not inspect {skipped} paths");
            lines(
                broken.join("\n"),
                "No broken links directly in /usr/bin or /usr/lib",
                "Broken system links",
                Warning,
            )
        }
        "keyring" => verify(
            "pacman",
            &["-Qkq", "archlinux-keyring"],
            "Arch keyring package files present",
            "Check the archlinux-keyring package",
        )?,
        "lock" => {
            let db = run("pacman-conf", &["DBPath"])?;
            ensure!(Path::new(db.trim()).is_absolute(), "Invalid database path");
            let lock = Path::new(db.trim()).join("db.lck");
            if lock.try_exists()? {
                result(
                    Info,
                    "Database lock present. Wait for active transactions.",
                    lock.display().to_string(),
                )
            } else {
                result(Passed, "No database lock found", "")
            }
        }
        "orphans" => lines(
            system::orphans()?.join("\n"),
            "No orphan packages",
            "Unneeded dependencies",
            Info,
        ),
        "ignored" => lines(
            run("pacman-conf", &["IgnorePkg", "IgnoreGroup"])?,
            "No package or group exclusions",
            "Configured upgrade exclusions",
            Info,
        ),
        "services" => lines(
            failed()?,
            "No failed system units",
            "Failed system units",
            Warning,
        ),
        "kernel" => kernel()?,
        "space" => capacity(
            &run("df", &["--output=pcent,avail,target", "-h", "/"])?,
            "storage",
        )?,
        "inodes" => capacity(
            &run("df", &["--output=ipcent,iavail,target", "/"])?,
            "inodes",
        )?,
        "dkms" => {
            let status = run("dkms", &["status"])?;
            if status.trim().is_empty() {
                result(Info, "No registered DKMS modules", "")
            } else if status
                .lines()
                .all(|s| s.trim_end().ends_with(": installed"))
            {
                result(Passed, "Listed DKMS modules are installed", status)
            } else {
                result(Warning, "Review incomplete DKMS entries", status)
            }
        }
        "configs" => {
            let (paths, skipped) = system::config_files();
            let mut finding = lines(
                paths.join("\n"),
                "No pending merges in readable paths",
                "Pending configuration files",
                Warning,
            );
            if skipped > 0 {
                if finding.level == Passed {
                    finding.level = Unknown
                }
                finding
                    .summary
                    .push_str(&format!(" · {skipped} paths skipped"));
            }
            finding
        }
        "journal" => {
            let log = journal("")?;
            if log.trim().is_empty() || log.trim() == "-- No entries --" {
                result(Info, "No errors visible in this boot's journal", "")
            } else {
                result(Warning, "Review current boot errors", log)
            }
        }
        "snapshots" => snapshots()?,
        "audit" => lines(
            run("arch-audit", &[])?,
            "No known package advisories reported",
            "Package advisories",
            Warning,
        ),
        "rebuild" => lines(
            run("checkrebuild", &[])?,
            "No rebuild candidates reported",
            "Review rebuild candidates",
            Warning,
        ),
        "mirrors" => {
            let age = fs::metadata("/etc/pacman.d/mirrorlist")?
                .modified()?
                .elapsed()?
                .as_secs()
                / 86400;
            result(
                Info,
                format!("Mirrorlist last modified {age} days ago"),
                "File age alone does not establish mirror synchronization.",
            )
        }
        _ => bail!("Unsupported diagnostic"),
    })
}
pub fn check(kind: &str) -> Finding {
    probe(kind).unwrap_or_else(|err| result(Unknown, "Check unavailable", format!("{err:#}")))
}

pub fn journal(unit: &str) -> Result<String> {
    let mut args = vec!["--boot", "--no-pager", "--lines=100", "--output=short-iso"];
    if unit.is_empty() {
        args.extend(["--priority=err"])
    } else {
        failed_service(unit)?;
        args.extend(["--unit", unit])
    }
    run("journalctl", &args)
}

pub fn history() -> Result<Vec<String>> {
    let raw = package_log()?;
    Ok(raw
        .lines()
        .rev()
        .filter(|line| {
            line.split_once(" [ALPM] ").is_some_and(|(_, event)| {
                [
                    "installed ",
                    "removed ",
                    "upgraded ",
                    "downgraded ",
                    "reinstalled ",
                ]
                .iter()
                .any(|prefix| event.starts_with(prefix))
            })
        })
        .take(500)
        .map(String::from)
        .collect())
}

#[cfg(test)]
mod tests {
    use super::*;
    #[test]
    fn transaction_boundaries() {
        assert_eq!(interrupted("unrelated").level, Unknown);
        assert_eq!(
            interrupted("[ALPM] transaction completed\n[ALPM] transaction started").level,
            Warning
        );
        assert_eq!(
            interrupted("[ALPM] transaction started\n[ALPM] transaction completed").level,
            Passed
        );
    }
    #[test]
    fn thresholds() {
        for (value, level) in [(89, Passed), (90, Warning), (100, Critical)] {
            assert_eq!(
                capacity(&format!("Use% Avail\n {value}% 3G /"), "storage")
                    .unwrap()
                    .level,
                level
            )
        }
        assert!(capacity("Use%\n - /", "inodes").is_err())
    }
    #[test]
    fn invalid_check_is_not_healthy() {
        assert_eq!(check("bad").level, Unknown)
    }
    #[test]
    fn unsafe_service_names() {
        for name in [
            "--now.service",
            "../foo.service",
            "sshd.socket",
            "a b.service",
        ] {
            assert!(failed_service(name).is_err())
        }
    }
}
