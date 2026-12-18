//! Settings and the Pacman timer must outlive the main WebView.
use crate::services::{packages, preferences};
use anyhow::{ensure, Context, Result};
use serde::{Deserialize, Serialize};
use std::{
    fs,
    path::PathBuf,
    sync::{
        atomic::{AtomicBool, Ordering},
        mpsc::{self, Receiver, RecvTimeoutError, Sender},
        Mutex,
    },
    time::Duration,
};
use tauri::{menu::MenuItem, AppHandle, Emitter, Manager, Wry};
use tempfile::NamedTempFile;

const RETRY_DELAY: Duration = Duration::from_secs(60);

#[derive(Clone, Debug, PartialEq)]
enum Command {
    Schedule(Option<Duration>),
    Refresh,
}

#[derive(Clone, Debug, Default, Deserialize, Serialize, PartialEq)]
#[serde(rename_all = "camelCase")]
pub struct Options {
    tray: bool,
    auto: bool,
    interval: u64,
    tray_icon: String,
}

impl Options {
    fn schedule(&self) -> Result<Option<Duration>> {
        ensure!(
            matches!(self.interval, 1 | 3 | 6 | 12 | 24),
            "Unsupported update interval"
        );
        Ok(self.auto.then(|| Duration::from_secs(self.interval * 3600)))
    }
}

pub struct Background {
    path: PathBuf,
    options: Mutex<Option<Options>>,
    pub keep_alive: AtomicBool,
    pub reviewing: AtomicBool,
    sender: Sender<Command>,
}

impl Background {
    pub fn start(app: &AppHandle, status: MenuItem<Wry>) -> Result<Self> {
        let path = app.path().app_config_dir()?.join("background.json");
        let options = match fs::read(&path) {
            Ok(data) => serde_json::from_slice::<Options>(&data)
                .ok()
                .filter(|o| o.schedule().is_ok()),
            Err(err) if err.kind() == std::io::ErrorKind::NotFound => None,
            Err(err) => {
                eprintln!("Cannot load background settings: {err}");
                None
            }
        };
        let (sender, receiver) = mpsc::channel();
        let handle = app.clone();
        std::thread::Builder::new()
            .name("pacman-checks".into())
            .spawn(move || worker(handle, status, receiver))?;
        if let Some(saved) = &options {
            if !saved.tray_icon.is_empty() {
                if let Err(err) = preferences::tray_icon(app, &saved.tray_icon) {
                    eprintln!("Using default icon: {err}")
                }
            }
            sender.send(Command::Schedule(saved.schedule()?))?;
        }
        Ok(Self {
            path,
            keep_alive: AtomicBool::new(options.as_ref().is_some_and(|s| s.tray)),
            reviewing: AtomicBool::new(false),
            options: Mutex::new(options),
            sender,
        })
    }

    pub fn refresh(&self) {
        let enabled = self
            .options
            .lock()
            .unwrap_or_else(|err| err.into_inner())
            .as_ref()
            .is_some_and(|o| o.auto);
        if enabled {
            let _ = self.sender.send(Command::Refresh);
        }
    }

    fn apply(&self, next: Options) -> Result<()> {
        let schedule = next.schedule()?;
        let mut current = self.options.lock().unwrap_or_else(|err| err.into_inner());
        if current.as_ref() == Some(&next) {
            return Ok(());
        }
        let dir = self.path.parent().context("Missing settings directory")?;
        fs::create_dir_all(dir)?;
        let temp = NamedTempFile::new_in(dir)?;
        serde_json::to_writer(temp.as_file(), &next)?;
        temp.persist(&self.path)?;
        self.keep_alive.store(next.tray, Ordering::Release);
        if current.as_ref().map(|o| o.schedule().ok().flatten()) != Some(schedule) {
            self.sender.send(Command::Schedule(schedule))?;
        }
        *current = Some(next);
        Ok(())
    }
}

#[tauri::command]
pub fn configure_background(
    state: tauri::State<Background>,
    options: Options,
) -> Result<(), String> {
    state
        .apply(options)
        .map_err(|e| format!("Cannot save background settings: {e:#}"))
}

#[tauri::command]
pub fn guard_window(state: tauri::State<Background>, active: bool) {
    state.reviewing.store(active, Ordering::Release);
}

pub fn send_update_notification(app: AppHandle, title: String, body: String) {
    let _ = std::thread::Builder::new()
        .name("notify-updates".into())
        .spawn(move || {
            let out = std::process::Command::new("/usr/bin/notify-send")
                .args([
                    "--app-name=ArchDeck",
                    "--icon=archdeck",
                    "--action=default=Open Updates",
                    &title,
                    &body,
                ])
                .output();
            match out {
                Ok(output) if output.status.success() => {
                    let action = String::from_utf8_lossy(&output.stdout);
                    if action.trim() == "default" {
                        crate::restore_to(&app, Some("/updates"));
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

fn next_wait(succeeded: bool, retried: &mut bool, interval: Duration) -> Duration {
    if succeeded {
        *retried = false;
        interval
    } else if !*retried {
        *retried = true;
        interval.min(RETRY_DELAY)
    } else {
        interval
    }
}

fn worker(app: AppHandle, status: MenuItem<Wry>, rx: Receiver<Command>) {
    let mut current_schedule = match rx.recv() {
        Ok(Command::Schedule(schedule)) => schedule,
        Ok(Command::Refresh) => None,
        Err(_) => return,
    };
    let mut previous = None;
    loop {
        let Some(interval) = current_schedule else {
            let _ = status.set_text("Update checks off");
            match rx.recv() {
                Ok(Command::Schedule(schedule)) => {
                    current_schedule = schedule;
                    continue;
                }
                Ok(Command::Refresh) => continue,
                Err(_) => return,
            }
        };
        let mut retried = false;
        loop {
            let _ = status.set_text("Checking for updates…");
            let result = packages::pacman_updates();
            // A setting may have changed during a network request.
            let mut schedule_changed = false;
            loop {
                match rx.try_recv() {
                    Ok(Command::Schedule(new)) => {
                        current_schedule = new;
                        schedule_changed = true;
                    }
                    Ok(Command::Refresh) => {}
                    Err(mpsc::TryRecvError::Disconnected) => return,
                    Err(mpsc::TryRecvError::Empty) => break,
                }
            }
            if schedule_changed {
                break;
            }
            let succeeded = match result {
                Ok(updates) => {
                    let count = updates.len();
                    let message = match count {
                        0 => "System up to date".to_string(),
                        1 => "1 system update available".to_string(),
                        n => format!("{n} system updates available"),
                    };
                    let _ = status.set_text(&message);
                    if count > 0 && previous != Some(count) {
                        if app.get_webview_window("main").is_some() {
                            let _ = app.emit_to("main", "system-updates", count);
                        }
                        send_update_notification(app.clone(), "ArchDeck".into(), message);
                    }
                    previous = Some(count);
                    true
                }
                Err(err) => {
                    let _ = status.set_text("Update check failed");
                    eprintln!("Pacman update check failed: {err:#}");
                    false
                }
            };
            let wait = next_wait(succeeded, &mut retried, interval);
            match rx.recv_timeout(wait) {
                Ok(Command::Schedule(new)) => {
                    current_schedule = new;
                    break;
                }
                Ok(Command::Refresh) | Err(RecvTimeoutError::Timeout) => continue,
                Err(RecvTimeoutError::Disconnected) => return,
            }
        }
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    #[test]
    fn schedule_validates_saved_settings() {
        let mut options = Options {
            interval: 6,
            ..Default::default()
        };
        assert_eq!(options.schedule().unwrap(), None);
        options.auto = true;
        assert_eq!(
            options.schedule().unwrap(),
            Some(Duration::from_secs(21600))
        );
        options.interval = 0;
        assert!(options.schedule().is_err());
    }
    #[test]
    fn failed_check_retries_once_quickly() {
        let interval = Duration::from_secs(3600);
        let mut retried = false;
        assert_eq!(next_wait(false, &mut retried, interval), RETRY_DELAY);
        assert!(retried);
        assert_eq!(next_wait(false, &mut retried, interval), interval);
        assert_eq!(next_wait(true, &mut retried, interval), interval);
        assert!(!retried);
    }
    #[test]
    fn settings_survive_recreation_without_duplicate_timer() {
        let dir = tempfile::tempdir().unwrap();
        let (sender, rx) = mpsc::channel();
        let bg = Background {
            path: dir.path().join("prefs.json"),
            options: Mutex::new(None),
            keep_alive: AtomicBool::new(false),
            reviewing: AtomicBool::new(false),
            sender,
        };
        let mut opt = Options {
            interval: 1,
            auto: true,
            tray: true,
            ..Default::default()
        };
        bg.apply(opt.clone()).unwrap();
        assert_eq!(
            rx.try_recv().unwrap(),
            Command::Schedule(Some(Duration::from_secs(3600)))
        );
        opt.tray_icon = "custom.png".into();
        bg.apply(opt.clone()).unwrap();
        bg.apply(opt.clone()).unwrap();
        assert!(rx.try_recv().is_err());
        bg.refresh();
        assert_eq!(rx.try_recv().unwrap(), Command::Refresh);
        assert_eq!(
            serde_json::from_slice::<Options>(&fs::read(&bg.path).unwrap()).unwrap(),
            opt
        );
        opt.auto = false;
        bg.apply(opt).unwrap();
        assert_eq!(rx.try_recv().unwrap(), Command::Schedule(None));
    }
}
