use super::{
    local,
    packages::{helper, scope},
    system, validate,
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

fn plan(r: &Request) -> Result<Vec<String>> {
    let p = &r.package;
    let id = p.id.as_str();
    let action = r.action.as_str();
    if matches!(action, "install" | "remove" | "firmware") {
        validate(id)?
    }
    let args = match (action, p.source.as_str()) {
        ("install", "Pacman" | "Chaotic-AUR") => {
            validate(&p.repo)?;
            return Ok(vec![
                "sudo".into(),
                "/usr/bin/pacman".into(),
                "-S".into(),
                "--needed".into(),
                "--".into(),
                format!("{}/{id}", p.repo),
            ]);
        }
        ("install", "AUR") => vec![helper(&r.helper)?, "-S", "--needed", "--", id],
        ("remove", "Pacman" | "AUR" | "Chaotic-AUR") => {
            vec!["sudo", "/usr/bin/pacman", "-Rs", "--", id]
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
            let mut steps = Vec::new();
            let h = helper(&r.helper)?;
            if Path::new("/usr/bin").join(h).is_file() {
                steps.push(format!("/usr/bin/{h} -Syu"));
            } else {
                steps.push("sudo /usr/bin/pacman -Syu".into());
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
        ("db-unlock", _) => {
            let db = super::run("pacman-conf", &["DBPath"])?;
            let lock = Path::new(db.trim()).join("db.lck");
            ensure!(lock.is_absolute(), "Invalid database path");
            return Ok(vec![
                "sudo".into(),
                "/usr/bin/rm".into(),
                "-f".into(),
                "--".into(),
                lock.display().to_string(),
            ]);
        }
        ("config-use-new", _) => {
            let base = super::system::valid_config_merge(id)?;
            return Ok(vec![
                "sudo".into(),
                "/usr/bin/mv".into(),
                "-f".into(),
                "--".into(),
                id.into(),
                base,
            ]);
        }
        ("config-remove", _) => {
            super::system::valid_config_merge(id)?;
            vec!["sudo", "/usr/bin/rm", "-f", "--", id]
        }
        ("cache", _) => vec!["sudo", "/usr/bin/paccache", "-rk2"],
        ("journal", _) => vec!["sudo", "/usr/bin/journalctl", "--vacuum-size=50M"],
        ("keys", _) => vec!["sudo", "/usr/bin/pacman-key", "--refresh-keys"],
        ("mirrors", _) => vec![
            "sudo",
            "/usr/bin/reflector",
            "--latest",
            "10",
            "--protocol",
            "https",
            "--sort",
            "rate",
            "--save",
            "/etc/pacman.d/mirrorlist",
        ],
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
        ("chaotic-enable", _) => vec![
            "sudo",
            "/usr/bin/sh",
            "-c",
            "pacman-key --recv-key 3056513887B78AEB --keyserver keyserver.ubuntu.com && pacman-key --lsign-key 3056513887B78AEB && pacman -U 'https://cdn-mirror.chaotic.cx/chaotic-aur/chaotic-keyring.pkg.tar.zst' 'https://cdn-mirror.chaotic.cx/chaotic-aur/chaotic-mirrorlist.pkg.tar.zst' && (grep -q '^\\[chaotic-aur\\]' /etc/pacman.conf || printf '\\n[chaotic-aur]\\nInclude = /etc/pacman.d/chaotic-mirrorlist\\n' >> /etc/pacman.conf) && pacman -Sy",
        ],
        ("chaotic-disable", _) => vec![
            "sudo",
            "/usr/bin/sh",
            "-c",
            "sed -i '/^\\[chaotic-aur\\]/,+1d' /etc/pacman.conf && pacman -Sy",
        ],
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
        ("ufw-enable", _) => vec!["sudo", "/usr/bin/ufw", "--force", "enable"],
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
        ("ufw-delete", _) => {
            let rule_action = r.package.scope.as_str();
            super::system::valid_ufw_rule(rule_action, id)?;
            return Ok(vec![
                "sudo".into(),
                "/usr/bin/ufw".into(),
                "--force".into(),
                "delete".into(),
                rule_action.into(),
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
        "upgrade" | "install" | "remove" | "file" | "self-update" | "chaotic-enable" | "chaotic-disable"
    ) {
        super::packages::invalidate_cache();
        if let Some(bg) = app.try_state::<crate::background::Background>() {
            bg.refresh();
        }
    }
    Ok(format!("{} finished", args[0]))
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::models::Package;
    #[test]
    fn rejects_options() {
        for s in ["-Rdd", "../etc", "a b", "foo\nbar", "", "x;sh"] {
            assert!(validate(s).is_err())
        }
    }
    #[test]
    fn no_unattended_remove() {
        let r = Request {
            action: "remove".into(),
            package: Package::new("Pacman", "archlinux-keyring", ""),
            ..Default::default()
        };
        assert_eq!(
            plan(&r).unwrap(),
            ["sudo", "/usr/bin/pacman", "-Rs", "--", "archlinux-keyring"]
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
}
