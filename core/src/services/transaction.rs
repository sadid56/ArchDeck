use super::{
    local,
    packages::{helper, scope},
    safety, system, validate,
};
use crate::models::Request;
use anyhow::{bail, ensure, Context, Result};
use portable_pty::{native_pty_system, CommandBuilder, MasterPty, PtySize};
use std::{
    io::{Read, Write},
    path::Path,
    sync::Mutex,
};
use tauri::{AppHandle, Emitter, Manager};

pub struct Terminal {
    pub master: Box<dyn MasterPty + Send>,
    pub input: Box<dyn Write + Send>,
}
#[derive(Default)]
pub struct Session {
    pub busy: Mutex<()>,
    pub terminal: Mutex<Option<Terminal>>,
}

fn unlock_plan(review: Option<safety::LockReview>, expected: &str) -> Result<Vec<String>> {
    let lock = review.context("No database lock to remove")?;
    ensure!(
        lock.identity == expected,
        "Lock changed. Refresh Maintenance and review again."
    );
    ensure!(
        lock.age_seconds >= safety::MIN_LOCK_AGE,
        "Database lock is too recent"
    );
    Ok(vec![
        "sudo".into(),
        "/usr/bin/python".into(),
        "-ISc".into(),
        include_str!("helpers/unlock.py").into(),
        lock.identity,
        safety::MIN_LOCK_AGE.to_string(),
    ])
}

fn plan(r: &Request) -> Result<Vec<String>> {
    let p = &r.package;
    let id = p.id.as_str();
    let action = r.action.as_str();
    if matches!(action, "install" | "remove" | "firmware") {
        validate(id)?
    }
    if matches!(action, "install" | "switch")
        && matches!(p.source.as_str(), "AUR" | "Pacman" | "Chaotic-AUR")
    {
        validate(id)?;
        ensure!(
            !id.contains('/') && !id.contains(':'),
            "Expected a bare package name"
        );
        let mut args: Vec<String> = if p.source == "AUR" {
            vec![helper(&r.helper)?.into(), "-S".into(), "--aur".into()]
        } else {
            validate(&p.repo)?;
            ensure!(
                !p.repo.contains('/') && (p.repo == "chaotic-aur") == (p.source == "Chaotic-AUR"),
                "Repository mismatch"
            );
            vec!["sudo".into(), "/usr/bin/pacman".into(), "-S".into()]
        };
        if action == "install" {
            args.push("--needed".into());
        }
        args.push("--".into());
        args.push(if p.source == "AUR" {
            id.into()
        } else {
            format!("{}/{id}", p.repo)
        });
        return Ok(args);
    }
    let args = match (action, p.source.as_str()) {
        ("remove", "Pacman" | "AUR" | "Chaotic-AUR") => {
            vec!["sudo", "/usr/bin/pacman", "-Rs", "--", id]
        }
        ("install", "Native") => {
            ensure!(
                super::system::is_native_dependency(id),
                "Unsupported dependency package"
            );
            vec!["sudo", "/usr/bin/pacman", "-S", "--needed", "--", id]
        }
        ("install", "Flatpak") => {
            validate(&p.repo)?;
            vec!["flatpak", "install", scope(&p.scope)?, &p.repo, id]
        }
        ("remove", "Flatpak") => vec!["flatpak", "uninstall", scope(&p.scope)?, id],
        ("upgrade", "Pacman") => vec!["sudo", "/usr/bin/pacman", "-Syu"],
        ("upgrade", "AUR") => vec![helper(&r.helper)?, "-Sua"],
        ("upgrade", "Flatpak") => vec!["flatpak", "update"],
        ("upgrade", "All") => {
            let mut steps = vec!["/usr/bin/sudo /usr/bin/pacman -Syu".to_string()];
            let h = helper(&r.helper)?;
            if Path::new("/usr/bin").join(h).is_file() {
                steps.push(format!("/usr/bin/{h} -Sua"));
            }
            if r.query == "flatpak" && Path::new("/usr/bin/flatpak").is_file() {
                steps.push("/usr/bin/flatpak update".into());
            }
            return Ok(vec!["sh".into(), "-c".into(), steps.join(" && ")]);
        }
        ("firmware", "Firmware") => vec!["fwupdmgr", "update", id],
        ("file", _) => {
            ensure!(
                Path::new(id).is_absolute() && Path::new(id).is_file(),
                "Choose a regular file"
            );
            ensure!(
                [".pkg.tar.zst", ".pkg.tar.gz", ".pkg.tar.xz"]
                    .iter()
                    .any(|ext| id.ends_with(ext)),
                "Unsupported package"
            );
            vec!["sudo", "/usr/bin/pacman", "-U", "--", id]
        }
        ("restart" | "service-restart", _) => {
            super::system::valid_service(id)?;
            vec!["sudo", "/usr/bin/systemctl", "restart", "--", id]
        }
        ("service-start", _) => {
            super::system::valid_service(id)?;
            vec!["sudo", "/usr/bin/systemctl", "start", "--", id]
        }
        ("service-stop", _) => {
            super::system::valid_service(id)?;
            vec!["sudo", "/usr/bin/systemctl", "stop", "--", id]
        }
        ("service-enable", _) => {
            super::system::valid_service(id)?;
            vec!["sudo", "/usr/bin/systemctl", "enable", "--", id]
        }
        ("service-disable", _) => {
            super::system::valid_service(id)?;
            vec!["sudo", "/usr/bin/systemctl", "disable", "--", id]
        }
        ("db-check", _) => vec!["sudo", "/usr/bin/pacman", "-Dk"],
        ("db-unlock", _) => return unlock_plan(safety::lock_review()?, &r.query),
        (
            "config-use-new" | "config-remove" | "chaotic-enable" | "chaotic-disable" | "mirrors",
            _,
        ) => {
            let mut args = vec![
                "sudo",
                "/usr/bin/python",
                "-ISc",
                include_str!("helpers/config.py"),
                action,
            ];
            if action == "mirrors" {
                ensure!(
                    system::mirror_status().0,
                    "Custom mirror configuration requires manual review"
                );
            }
            if action.starts_with("config-") {
                system::valid_config_merge(id)?;
                args.push(id);
            }
            args
        }
        ("cache", _) => vec!["sudo", "/usr/bin/paccache", "-rk2"],
        ("journal", _) => vec!["sudo", "/usr/bin/journalctl", "--vacuum-size=50M"],
        ("keys", _) => vec!["sudo", "/usr/bin/pacman-key", "--refresh-keys"],
        ("orphans", _) => {
            let names = system::orphans()?;
            ensure!(!names.is_empty(), "No verified orphans");
            let mut args = vec![
                "sudo".into(),
                "/usr/bin/pacman".into(),
                "-Rs".into(),
                "--".into(),
            ];
            for name in names {
                validate(&name)?;
                args.push(name)
            }
            return Ok(args);
        }
        ("self-update", _) => {
            let path = std::env::current_exe()?;
            let owner = super::run(
                "pacman",
                &[
                    "-Qoq",
                    "--",
                    path.to_str().context("Invalid executable path")?,
                ],
            )?;
            ensure!(
                matches!(owner.trim(), "archdeck" | "archdeck-git"),
                "This build is not managed by Pacman"
            );
            return Ok(vec![
                helper(&r.helper)?.into(),
                "-S".into(),
                "--".into(),
                owner.trim().into(),
            ]);
        }
        ("compare", _) => {
            let path = Path::new(id);
            ensure!(
                path.starts_with("/etc")
                    && matches!(
                        path.extension().and_then(|s| s.to_str()),
                        Some("pacnew" | "pacsave")
                    )
                    && path.canonicalize()? == path,
                "Invalid config file"
            );
            let diff = ["meld", "kdiff3", "kate"]
                .into_iter()
                .find(|tool| Path::new("/usr/bin").join(tool).is_file())
                .context("Install meld, kdiff3 or kate")?;
            return Ok(vec![
                diff.into(),
                path.with_extension("").display().to_string(),
                id.into(),
            ]);
        }
        ("ufw-enable", _) => vec!["sudo", "/usr/bin/ufw", "enable"],
        ("ufw-disable", _) => vec!["sudo", "/usr/bin/ufw", "disable"],
        ("ufw-add", _) => {
            let rule_action = r.package.scope.as_str();
            super::system::valid_ufw_rule(rule_action, id)?;
            return Ok(vec![
                "sudo".into(),
                "/usr/bin/ufw".into(),
                rule_action.into(),
                id.into(),
            ]);
        }
        ("ufw-delete", _) => vec![
            "sudo",
            "/usr/bin/python",
            "-ISc",
            include_str!("helpers/ufw.py"),
        ],
        ("ufw-status", _) => vec!["sudo", "/usr/bin/ufw", "status", "verbose"],
        ("firewalld-status", _) => vec!["sudo", "/usr/bin/firewall-cmd", "--list-all"],
        ("firewalld-reload", _) => vec!["sudo", "/usr/bin/firewall-cmd", "--reload"],
        ("firewalld-add-port", _) => {
            super::system::valid_firewalld_port(id)?;
            return Ok(vec![
                "sudo".into(),
                "/usr/bin/sh".into(),
                "-c".into(),
                "firewall-cmd --permanent --add-port=\"$1\" && firewall-cmd --reload".into(),
                "archdeck".into(),
                id.into(),
            ]);
        }
        ("firewalld-remove-port", _) => {
            super::system::valid_firewalld_port(id)?;
            return Ok(vec![
                "sudo".into(),
                "/usr/bin/sh".into(),
                "-c".into(),
                "firewall-cmd --permanent --remove-port=\"$1\" && firewall-cmd --reload".into(),
                "archdeck".into(),
                id.into(),
            ]);
        }
        _ => bail!("Invalid action or package source"),
    };
    Ok(args.into_iter().map(String::from).collect())
}

pub fn execute(app: AppHandle, r: Request) -> Result<String> {
    let session = app.state::<Session>();
    let _lock = session
        .busy
        .try_lock()
        .map_err(|_| anyhow::anyhow!("A transaction is already running"))?;
    let p = &r.package;
    if r.action == "remove" && matches!(p.source.as_str(), "Archive" | "AppImage") {
        return local::remove(p);
    }
    if r.action == "file"
        && ![".pkg.tar.gz", ".pkg.tar.zst", ".pkg.tar.xz"]
            .iter()
            .any(|ext| p.id.ends_with(ext))
    {
        return local::install(Path::new(&p.id));
    }
    let args = plan(&r)?;
    if matches!(
        r.action.as_str(),
        "upgrade"
            | "self-update"
            | "chaotic-enable"
            | "chaotic-disable"
            | "install"
            | "switch"
            | "file"
    ) && p.source != "Flatpak"
    {
        safety::upgrade_space()?;
    }
    if (r.action == "remove" && p.source != "Flatpak") || r.action == "orphans" {
        safety::check_removal(&args[4..])?;
    }
    if matches!(r.action.as_str(), "install" | "switch")
        && matches!(p.source.as_str(), "AUR" | "Pacman" | "Chaotic-AUR")
    {
        let installed = super::run("pacman", &["-Qq"])?
            .lines()
            .any(|name| name == p.id);
        ensure!(
            installed == (r.action == "switch"),
            "Package state changed. Refresh and review again."
        );
    }
    let upgrade = (p.source != "Flatpak"
        && matches!(
            r.action.as_str(),
            "upgrade" | "chaotic-enable" | "chaotic-disable"
        ))
    .then(super::origins::Upgrade::capture);
    let before = if r.action == "switch" {
        Some(super::origins::current(&p.id)?)
    } else {
        None
    };
    let mut command = CommandBuilder::new(format!("/usr/bin/{}", args[0]));
    command.args(&args[1..]);
    command.env("TERM", "xterm-256color");
    command.env("CLICOLOR_FORCE", "1");
    command.env("FORCE_COLOR", "1");
    let pair = native_pty_system().openpty(PtySize {
        rows: 16,
        cols: 90,
        pixel_width: 0,
        pixel_height: 0,
    })?;
    let mut output = pair.master.try_clone_reader()?;
    let input = pair.master.take_writer()?;
    let mut child = pair
        .slave
        .spawn_command(command)
        .with_context(|| format!("Cannot run {}. Check that it is installed.", args[0]))?;
    drop(pair.slave);
    *session.terminal.lock().unwrap_or_else(|e| e.into_inner()) = Some(Terminal {
        master: pair.master,
        input,
    });
    let _ = app.emit("ready", ());
    let mut buf = [0u8; 8192];
    let read_error = loop {
        match output.read(&mut buf) {
            Ok(0) => break None,
            Ok(n) => {
                let _ = app.emit("output", &buf[..n]);
            }
            Err(e) if e.raw_os_error() == Some(5) => break None,
            Err(e) if e.kind() == std::io::ErrorKind::Interrupted => continue,
            Err(e) => break Some(e),
        }
    };
    session
        .terminal
        .lock()
        .unwrap_or_else(|e| e.into_inner())
        .take();
    let status = child.wait()?;
    super::packages::invalidate_cache();
    if let Some(e) = read_error {
        return Err(e.into());
    }
    ensure!(
        status.success(),
        "{} exited with code {}. Review the terminal output.",
        args[0],
        status.exit_code()
    );
    if matches!(
        r.action.as_str(),
        "upgrade"
            | "install"
            | "switch"
            | "remove"
            | "file"
            | "self-update"
            | "chaotic-enable"
            | "chaotic-disable"
    ) {
        if let Some(bg) = app.try_state::<crate::background::Background>() {
            bg.refresh();
        }
    }
    if let Some(notifier) = app.try_state::<crate::notifier::Notifier>() {
        notifier.scan_system();
    }
    if let Some(upgrade) = upgrade {
        if let Err(e) = upgrade.and_then(|u| u.refresh(&p.source)) {
            return Ok(format!(
                "Upgrade finished. Source tracking unavailable: {e}"
            ));
        }
    }
    if let Err(e) = super::origins::record(&r, before) {
        return Ok(format!(
            "{} finished. Could not save package origin: {e}",
            args[0]
        ));
    }
    Ok(format!("{} finished", args[0]))
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::models::Package;
    #[test]
    fn unlock_requires_the_reviewed_identity_and_minimum_age() {
        let review = |age_seconds| {
            Some(safety::LockReview {
                path: "/example/db.lck".into(),
                age_seconds,
                minimum_seconds: safety::MIN_LOCK_AGE,
                identity: "1:2:3".into(),
            })
        };
        assert!(unlock_plan(None, "1:2:3").is_err());
        assert!(unlock_plan(review(299), "1:2:3").is_err());
        assert!(unlock_plan(review(3600), "").is_err());
        assert!(unlock_plan(review(3600), "1:2:4").is_err());
        let args = unlock_plan(review(300), "1:2:3").unwrap();
        assert_eq!(&args[4..], ["1:2:3", "300"]);
    }

    #[test]
    fn repository_changes_request_full_upgrade() {
        for action in ["chaotic-enable", "chaotic-disable"] {
            let args = plan(&Request {
                action: action.into(),
                ..Default::default()
            })
            .unwrap();
            assert_eq!(args.last().unwrap(), action);
            assert!(args[3].contains(r#"run("pacman", "-Syu")"#));
        }
    }
    #[test]
    fn explicit_source_and_reinstall() {
        for helper in ["yay", "paru"] {
            let mut r = Request {
                action: "install".into(),
                helper: helper.into(),
                package: Package::new("AUR", "example", ""),
                ..Default::default()
            };
            assert_eq!(
                plan(&r).unwrap(),
                [helper, "-S", "--aur", "--needed", "--", "example"]
            );
            r.action = "switch".into();
            assert_eq!(plan(&r).unwrap(), [helper, "-S", "--aur", "--", "example"]);
            r.package.source = "Chaotic-AUR".into();
            r.package.repo = "chaotic-aur".into();
            assert_eq!(
                plan(&r).unwrap(),
                ["sudo", "/usr/bin/pacman", "-S", "--", "chaotic-aur/example"]
            );
            r.package.repo = "core".into();
            assert!(plan(&r).is_err());
        }
    }
    #[test]
    fn rejects_options() {
        for s in ["-Rdd", "../etc", "a b", "foo\nbar", "", "x;sh"] {
            assert!(validate(s).is_err())
        }
    }
    #[test]
    fn ufw_never_forces_confirmation() {
        for action in ["ufw-enable", "ufw-delete", "ufw-status"] {
            let args = plan(&Request {
                action: action.into(),
                ..Default::default()
            })
            .unwrap();
            assert!(!args.iter().any(|a| a.contains("--force")));
            if action == "ufw-delete" {
                assert!(args.last().unwrap().contains("numbered"))
            }
        }
    }
    #[test]
    fn no_unattended_remove() {
        let r = Request {
            action: "remove".into(),
            package: Package::new("Pacman", "example-app", ""),
            ..Default::default()
        };
        assert_eq!(
            plan(&r).unwrap(),
            ["sudo", "/usr/bin/pacman", "-Rs", "--", "example-app"]
        )
    }
    #[test]
    fn scoped_flatpak() {
        let mut r = Request {
            action: "remove".into(),
            package: Package::new("Flatpak", "app/org.app/x86_64/stable", ""),
            ..Default::default()
        };
        assert!(plan(&r).is_err());
        r.package.scope = "user".into();
        assert_eq!(plan(&r).unwrap()[2], "--user")
    }
    #[test]
    fn rejects_custom_helper() {
        assert!(helper("/tmp/other").is_err())
    }
    #[test]
    fn firewalld_port_actions_validate_and_reload() {
        let mut r = Request {
            action: "firewalld-add-port".into(),
            package: Package::new("Firewall", "8080/tcp", ""),
            ..Default::default()
        };
        let planned = plan(&r).unwrap();
        assert_eq!(planned.last().map(String::as_str), Some("8080/tcp"));
        assert!(planned.iter().any(|a| a.contains("--reload")));

        r.action = "firewalld-remove-port".into();
        r.package.id = "8080/tcp;rm".into();
        assert!(plan(&r).is_err());
    }
    #[test]
    fn native_dependency_install_validates_allowlist() {
        let valid = Request {
            action: "install".into(),
            package: Package::new("Native", "meld", ""),
            ..Default::default()
        };
        assert_eq!(
            plan(&valid).unwrap(),
            ["sudo", "/usr/bin/pacman", "-S", "--needed", "--", "meld"]
        );
        let invalid = Request {
            action: "install".into(),
            package: Package::new("Native", "unknown-pkg", ""),
            ..Default::default()
        };
        assert!(plan(&invalid).is_err());
    }
}
