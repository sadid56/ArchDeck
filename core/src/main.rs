mod commands;
mod models;
mod services;
use services::transaction::Session;
use std::sync::atomic::{AtomicBool, Ordering};
use tauri::{
    menu::{Menu, MenuItem},
    tray::TrayIconBuilder,
    Manager,
};
static TRAY: AtomicBool = AtomicBool::new(false);
#[tauri::command]
fn minimize(enabled: bool) {
    TRAY.store(enabled, Ordering::Relaxed)
}
#[tauri::command]
fn inventory_ready(app: tauri::AppHandle, count: usize) {
    if std::env::args().nth(1).as_deref() == Some("--smoke-test") {
        let expected = services::run("pacman", &["-Qq"]).map(|data| data.lines().count());
        let valid = count > 0 && expected.is_ok_and(|n| n == count);
        eprintln!("ArchDeck rendered {count} installed packages");
        app.exit(if valid { 0 } else { 1 });
    }
}
fn main() {
    if std::env::args().nth(1).as_deref() == Some("--version") {
        println!("archdeck {}", services::preferences::VERSION);
        return;
    }
    tauri::Builder::default()
        .manage(Session::default())
        .plugin(tauri_plugin_dialog::init())
        .plugin(tauri_plugin_opener::init())
        .setup(|app| {
            let show = MenuItem::with_id(app, "show", "Open ArchDeck", true, None::<&str>)?;
            let quit = MenuItem::with_id(app, "quit", "Quit", true, None::<&str>)?;
            let menu = Menu::with_items(app, &[&show, &quit])?;
            TrayIconBuilder::with_id("archdeck")
                .icon(app.default_window_icon().unwrap().clone())
                .menu(&menu)
                .on_menu_event(|app, event| {
                    if event.id() == "quit" && app.state::<Session>().busy.try_lock().is_ok() {
                        app.exit(0)
                    } else if let Some(win) = app.get_webview_window("main") {
                        let _ = win.show();
                        let _ = win.set_focus();
                    }
                })
                .build(app)?;
            if std::env::args().nth(1).as_deref() == Some("--tray") {
                if let Some(window) = app.get_webview_window("main") {
                    window.hide()?
                }
            }
            Ok(())
        })
        .on_window_event(|win, event| {
            if let tauri::WindowEvent::CloseRequested { api, .. } = event {
                if win.state::<Session>().busy.try_lock().is_err() {
                    api.prevent_close()
                } else if TRAY.load(Ordering::Relaxed) {
                    api.prevent_close();
                    let _ = win.hide();
                }
            }
        })
        .invoke_handler(tauri::generate_handler![
            minimize,
            inventory_ready,
            commands::autostart,
            commands::tray_icon,
            commands::version,
            commands::release,
            commands::list,
            commands::details,
            commands::backup,
            commands::diagnose,
            commands::history,
            commands::journal,
            commands::news,
            commands::audit,
            commands::transaction,
            commands::input,
            commands::resize
        ])
        .run(tauri::generate_context!())
        .expect("ArchDeck failed to start")
}
