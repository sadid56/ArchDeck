use crate::{
    models::{Package, PageRequest, PageResponse, Request},
    services::{
        packages, system,
        transaction::{self, Session},
    },
};
use std::io::Write;
use tauri::{AppHandle, Manager, State};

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
pub async fn list_page(request: PageRequest) -> Result<PageResponse, String> {
    task(move || packages::list_page(request)).await
}
#[tauri::command]
pub async fn details(package: Package) -> Result<String, String> {
    task(move || packages::details(package)).await
}
#[tauri::command]
pub async fn package_icon(id: String, name: String) -> Result<Option<String>, String> {
    task(move || Ok(packages::package_icon(&id, &name))).await
}
#[tauri::command]
pub async fn chaotic_status() -> Result<packages::ChaoticStatus, String> {
    task(packages::chaotic_status).await
}
#[tauri::command]
pub async fn integrations() -> Result<packages::Integrations, String> {
    task(|| Ok(packages::integrations())).await
}
#[tauri::command]
pub async fn dependencies() -> Result<Vec<system::DependencyStatus>, String> {
    task(|| Ok(system::dependencies())).await
}
#[tauri::command]
pub async fn overview_stats() -> Result<system::OverviewStats, String> {
    task(|| Ok(system::overview_stats())).await
}
#[tauri::command]
pub async fn maintenance_stats() -> Result<system::MaintenanceStats, String> {
    task(|| Ok(system::maintenance_stats())).await
}
#[tauri::command]
pub async fn mirrors() -> Result<Vec<system::MirrorEntry>, String> {
    task(system::mirrors).await
}
#[tauri::command]
pub async fn services() -> Result<Vec<system::ServiceUnit>, String> {
    task(system::services).await
}
#[tauri::command]
pub async fn configs() -> Result<system::ConfigStatus, String> {
    task(|| Ok(system::configs())).await
}
#[tauri::command]
pub async fn config_diff(path: String) -> Result<String, String> {
    task(move || system::config_diff(&path)).await
}
#[tauri::command]
pub async fn logs(source: String, unit: String) -> Result<String, String> {
    task(move || system::logs(&source, &unit)).await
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
pub async fn security_status() -> Result<system::SecurityStatus, String> {
    task(|| Ok(system::security_status())).await
}
#[tauri::command]
pub async fn firewall_details(name: String) -> Result<system::FirewallDetails, String> {
    task(move || system::firewall_details(&name)).await
}
#[tauri::command]
pub async fn arch_audit() -> Result<String, String> {
    task(system::arch_audit).await
}
#[tauri::command]
pub fn notify_desktop(app: AppHandle, title: String, body: String) {
    if let Some(notifier) = app.try_state::<crate::notifier::Notifier>() {
        notifier.send(crate::notifier::Notice::custom(
            title,
            body,
            Some("/updates".into()),
        ));
    }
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
