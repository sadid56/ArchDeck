mod background;
mod notifier;
use background::Background;
use notifier::Notifier;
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
fn protected(app: &tauri::AppHandle) -> bool {
    app.state::<Background>().reviewing.load(Ordering::Acquire)
        || app.state::<Session>().busy.try_lock().is_err()
}
fn open_main(app: &tauri::AppHandle) -> tauri::Result<()> {
    if let Some(win) = app.get_webview_window("main") {
        win.unminimize()?;
        win.show()?;
        win.set_focus()
    } else {
        tauri::WebviewWindowBuilder::from_config(app, &app.config().app.windows[0])?.build()?;
        Ok(())
    }
}
static PENDING_ROUTE: std::sync::Mutex<Option<String>> = std::sync::Mutex::new(None);

pub fn restore_to(app: &tauri::AppHandle, route: Option<&str>) {
    if let Some(path) = route {
        if let Ok(mut guard) = PENDING_ROUTE.lock() {
            *guard = Some(path.to_string());
        }
    }
    let handle = app.clone();
    let target = route.map(String::from);
    if let Err(err) = app.run_on_main_thread(move || {
        if let Err(err) = open_main(&handle) {
            eprintln!("Cannot open ArchDeck: {err}");
            return;
        }
        if let Some(path) = target {
            use tauri::Emitter;
            let _ = handle.emit_to("main", "navigate", path);
        }
    }) {
        eprintln!("Cannot schedule window restore: {err}")
    }
}
fn restore(app: &tauri::AppHandle) {
    restore_to(app, None);
}
#[tauri::command]
fn take_pending_route() -> Option<String> {
    PENDING_ROUTE.lock().ok().and_then(|mut guard| guard.take())
}

static SMOKE_REOPEN: AtomicBool = AtomicBool::new(false);
fn smoke_test() -> bool {
    std::env::args().nth(1).as_deref() == Some("--smoke-test")
}
#[tauri::command]
fn inventory_ready(app: tauri::AppHandle, count: usize) {
    if smoke_test() {
        let expected = services::run("pacman", &["-Qq"]).map(|data| data.lines().count());
        let valid = count > 0 && expected.is_ok_and(|n| n == count);
        eprintln!("ArchDeck rendered {count} installed packages");
        if valid && !SMOKE_REOPEN.swap(true, Ordering::SeqCst) {
            if let Some(win) = app.get_webview_window("main") {
                if win.close().is_ok() {
                    return;
                }
            }
            app.exit(1);
        } else {
            app.exit(if valid { 0 } else { 1 })
        }
    }
}
fn main() {
    if std::env::args().nth(1).as_deref() == Some("--version") {
        println!("archdeck {}", services::preferences::VERSION);
        return;
    }
    tauri::Builder::default()
        .plugin(tauri_plugin_single_instance::init(|app, args, _| {
            if !args.iter().any(|arg| arg == "--tray") {
                restore(app)
            }
        }))
        .manage(Session::default())
        .plugin(tauri_plugin_dialog::init())
        .plugin(tauri_plugin_opener::init())
        .setup(|app| {
            let show = MenuItem::with_id(app, "show", "Open ArchDeck", true, None::<&str>)?;
            let quit = MenuItem::with_id(app, "quit", "Quit", true, None::<&str>)?;
            let status =
                MenuItem::with_id(app, "status", "Update checks off", false, None::<&str>)?;
            let menu = Menu::with_items(app, &[&show, &status, &quit])?;
            TrayIconBuilder::with_id("archdeck")
                .icon(services::preferences::default_tray_icon()?)
                .menu(&menu)
                .on_menu_event(|app, event| {
                    if event.id() == "quit" && !protected(app) {
                        app.exit(0)
                    } else {
                        restore(app)
                    }
                })
                .build(app)?;
            let notifier = Notifier::start(app.handle())?;
            if !smoke_test() {
                notifier.scan_system();
                notifier.check_news();
            }
            app.manage(notifier);
            app.manage(Background::start(app.handle(), status)?);
            if !std::env::args().skip(1).any(|arg| arg == "--tray") && !smoke_test() {
                open_main(app.handle())?;
            }
            Ok(())
        })
        .on_window_event(|win, event| {
            if let tauri::WindowEvent::CloseRequested { api, .. } = event {
                if protected(win.app_handle()) {
                    api.prevent_close()
                }
                // Otherwise let Tauri destroy the window and its WebView.
            }
        })
        .invoke_handler(tauri::generate_handler![
            background::configure_background,
            background::guard_window,
            inventory_ready,
            commands::autostart,
            commands::tray_icon,
            commands::version,
            commands::release,
            commands::list,
            commands::list_page,
            commands::details,
            commands::package_icon,
            commands::chaotic_status,
            commands::integrations,
            commands::dependencies,
            commands::overview_stats,
            commands::maintenance_stats,
            commands::mirrors,
            commands::services,
            commands::configs,
            commands::config_diff,
            commands::logs,
            commands::news,
            commands::audit,
            commands::security_status,
            commands::firewall_details,
            commands::arch_audit,
            commands::notify_desktop,
            take_pending_route,
            commands::transaction,
            commands::input,
            commands::resize
        ])
        .build(tauri::generate_context!())
        .expect("ArchDeck failed to start")
        .run(|app, event| match event {
            tauri::RunEvent::Ready if smoke_test() => {
                assert!(app.webview_windows().is_empty());
                restore(app);
            }
            // Tauri uses a code for explicit Quit, and None for the last window.
            tauri::RunEvent::ExitRequested {
                code: None, api, ..
            } => {
                if smoke_test() {
                    api.prevent_exit();
                    assert!(app.webview_windows().is_empty());
                    restore(app);
                } else if app.state::<Background>().keep_alive.load(Ordering::Acquire) {
                    api.prevent_exit()
                }
            }
            _ => {}
        });
}
