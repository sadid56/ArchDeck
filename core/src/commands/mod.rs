use crate::{
    models::{Package, Request},
    services::{
        packages, system,
        transaction::{self, Session},
    },
};
use std::io::Write;
use tauri::{AppHandle, State};

async fn task<T: Send + 'static>(
    f: impl FnOnce() -> anyhow::Result<T> + Send + 'static,
) -> Result<T, String> {
    tauri::async_runtime::spawn_blocking(f)
        .await
        .map_err(|e| e.to_string())?
        .map_err(|e| format!("{e:#}"))
}
#[tauri::command]
pub async fn list(request: Request) -> Result<Vec<Package>, String> {
    task(move || packages::list(request)).await
}
#[tauri::command]
pub async fn details(package: Package) -> Result<String, String> {
    task(move || packages::details(package)).await
}
#[tauri::command]
pub async fn backup() -> Result<Option<crate::services::backup::Backup>, String> {
    task(crate::services::backup::inventory).await
}
#[tauri::command]
pub async fn news() -> Result<Vec<system::News>, String> {
    task(system::news).await
}
#[tauri::command]
pub async fn audit() -> Result<String, String> {
    task(|| Ok(system::security())).await
}
#[tauri::command]
pub async fn transaction(app: AppHandle, request: Request) -> Result<String, String> {
    task(move || transaction::execute(app, request)).await
}
#[tauri::command]
pub fn input(state: State<Session>, data: String) -> Result<(), String> {
    let mut guard = state.terminal.lock().map_err(|e| e.to_string())?;
    if let Some(term) = guard.as_mut() {
        term.input
            .write_all(data.as_bytes())
            .map_err(|e| e.to_string())?
    }
    Ok(())
}
#[tauri::command]
pub fn resize(state: State<Session>, cols: u16, rows: u16) -> Result<(), String> {
    let guard = state.terminal.lock().map_err(|e| e.to_string())?;
    if let Some(term) = guard.as_ref() {
        term.master
            .resize(portable_pty::PtySize {
                cols,
                rows,
                pixel_width: 0,
                pixel_height: 0,
            })
            .map_err(|e| e.to_string())?
    }
    Ok(())
}

#[tauri::command]
pub async fn autostart(enabled: bool) -> Result<(), String> {
    task(move || crate::services::preferences::autostart(enabled)).await
}
#[tauri::command]
pub async fn tray_icon(app: AppHandle, path: String) -> Result<(), String> {
    task(move || crate::services::preferences::tray_icon(&app, &path)).await
}
#[tauri::command]
pub async fn release() -> Result<String, String> {
    task(crate::services::preferences::release).await
}
#[tauri::command]
pub fn version() -> &'static str {
    crate::services::preferences::VERSION
}

use crate::services::doctor;
#[tauri::command]
pub async fn diagnose(kind: String) -> Result<doctor::Finding, String> {
    task(move || Ok(doctor::check(&kind))).await
}
#[tauri::command]
pub async fn history() -> Result<Vec<String>, String> {
    task(doctor::history).await
}
#[tauri::command]
pub async fn journal(unit: String) -> Result<String, String> {
    task(move || doctor::journal(&unit)).await
}
