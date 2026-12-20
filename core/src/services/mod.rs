pub mod local;
mod origins;
pub mod packages;
pub mod preferences;
pub mod safety;
pub mod system;
pub mod transaction;
use anyhow::{ensure, Context, Result};
use std::process::{Command, Stdio};

pub fn run(bin: &str, args: &[&str]) -> Result<String> {
    read(bin, args, &[])
}

pub fn read(bin: &str, args: &[&str], empty_codes: &[i32]) -> Result<String> {
    if !std::path::Path::new("/usr/bin").join(bin).is_file() {
        let package = match bin {
            "fwupdmgr" => "fwupd",
            "checkupdates" => "pacman-contrib",
            other => other,
        };
        anyhow::bail!("{bin} unavailable. Install {package} to enable this feature.")
    }
    let mut command = Command::new("/usr/bin/timeout");
    command
        .args(["-k", "3", "90"])
        .arg(format!("/usr/bin/{bin}"));
    if bin == "curl" {
        command.args(["-q", "--proto", "=https", "--max-filesize", "16777216"]);
    }
    let out = command
        .args(args)
        .env("LC_ALL", "C")
        .env("COLUMNS", "0")
        .stdin(Stdio::null())
        .output()
        .with_context(|| format!("Cannot start {bin}"))?;
    if !out.status.success() {
        let err = String::from_utf8_lossy(&out.stderr);
        if out
            .status
            .code()
            .is_some_and(|code| empty_codes.contains(&code))
            && (err.trim().is_empty() || bin == "fwupdmgr" || bin == "checkupdates")
        {
            return Ok(String::new());
        }
        anyhow::bail!(
            "{bin} ({}): {} {}",
            out.status,
            err.trim(),
            String::from_utf8_lossy(&out.stdout).trim()
        )
    }
    Ok(String::from_utf8_lossy(&out.stdout).into_owned())
}

pub fn validate(id: &str) -> Result<()> {
    ensure!(
        !id.is_empty()
            && !id.starts_with('-')
            && id
                .split('/')
                .all(|s| s != "." && s != ".." && !s.is_empty() && !s.starts_with('-'))
            && id
                .bytes()
                .all(|b| b.is_ascii_alphanumeric() || b"@._+/-:".contains(&b)),
        "Invalid target: {id}"
    );
    Ok(())
}
