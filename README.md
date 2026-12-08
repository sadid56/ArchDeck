<div align="center">
  <img src="assets/icon/archdeck_icon.png" alt="ArchDeck Logo" width="84" height="84" />
  <h1>ArchDeck</h1>
  <p>All-in-One Package &amp; System Manager for Arch Linux</p>
</div>

---

## Supported Formats

- **Pacman** — Official Arch repositories (`pacman -S`, full `pacman -Syu` via Polkit)
- **AUR** — AUR RPC v5 search & non-root builds via `paru` or `yay` (with conflict guard)
- **Chaotic-AUR** — Pre-built AUR binary repository with 1-click setup
- **Flatpak** — User-scoped (`--user`) Flathub apps
- **Snap** — Snapcraft packages (with automatic `--classic` support)
- **AppImage** — Drag-and-drop integration, icon extraction, `.desktop` generation, and GitHub updates
- **Tarballs** — `.tar.gz`, `.tar.xz`, `.tar.zst`, `.tar.bz2` extraction with smart binary/icon detection and `.desktop` launchers
- **KDE Plasma Widgets** — Dedicated DE-aware **Widgets** tab (shown only on KDE Plasma) for KDE Store search, install, update, and removal

## Features

- **Explore & Installed:** Unified search, dynamic source dropdown (auto-hides uninstalled backends), and bulk uninstall
- **Updates Center:** Unified updates across Pacman, Chaotic-AUR, AUR, Flatpak, Snap, and AppImages
- **Maintenance & Health:** Pacman `db.lck` lock indicator, `.pacnew` diff & merge, running kernel/reboot check, disk usage, systemd/journal/DB/`arch-audit` checks, orphan & cache cleanup, Bangladesh/Global mirror latency test & `reflector` refresh, and last 4 Arch Linux News
- **Error Logs:** Live `journalctl` system & kernel error viewer with `Important` / `Review` / `Ignorable` severity badges, failed `systemd` service logs, and 1-click service restart
- **System & Firmware:** LVFS firmware updates (`fwupdmgr`), System Tray, background update checks & notifications, and XDG Autostart
- **Live Console & Material 3:** Collapsible real-time console drawer, Dark/Light/Auto modes, dynamic accent colors, and `Noto Sans` typography

## Getting Started (Arch Linux)

Install the Linux desktop build dependencies:

```bash
sudo pacman -S --needed clang cmake ninja pkgconf gtk3 libayatana-appindicator
```

Generate the Linux runner (first time only) and launch the native desktop app:

```bash
flutter create --platforms=linux .
flutter pub get
flutter run -d linux
```

### Build & Test

```bash
flutter build linux --release
# Binary: build/linux/x64/release/bundle/archdeck

flutter test
```
