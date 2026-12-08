<div align="center">
  <img src="assets/icon/pkgbay_icon.png" alt="PkgBay Logo" width="96" height="96" />
  <h1>PkgBay</h1>
  <p><strong>Unified Package &amp; Application Manager for Arch Linux &amp; KDE Plasma</strong></p>
  <p>Built with Flutter · Material 3 · Noto Sans · Riverpod</p>
</div>

---

## Overview

**PkgBay** brings all of Arch Linux's software ecosystems into a single, clean **Material 3** desktop interface—so you can search, install, update, and remove software without juggling multiple CLI tools.

### Supported Formats
1. **Official Arch Repositories (`pacman`)** — Native search, install (`pacman -S`), and safe full-system upgrades (`pacman -Syu` via `pkexec` / KDE Polkit).
2. **Arch User Repository (`AUR`)** — Fast async search via the **AUR RPC v5 JSON API** and non-root builds using **`paru`** or **`yay`**.
3. **Chaotic-AUR (`chaotic-aur`)** — Pre-built AUR binary repository support with a 1-click setup helper in **Settings**.
4. **Flatpak (`flatpak` / Flathub)** — User-scoped (`--user`) search, install, update, and removal without root prompts.
5. **Snap (`snap` / Snapcraft)** — Search, install (with automatic `--classic` detection), update, and removal.
6. **AppImage (`.AppImage`)** — Drag-and-drop integration with `--appimage-extract` icon/metadata parsing, `.desktop` entry generation, and GitHub Releases auto-updates.
7. **Tarballs (`.tar.gz`, `.tar.xz`, `.tar.zst`, `.tar.bz2`)** — Smart ELF binary & icon heuristic detection, extraction to `~/Applications`, optional `~/.local/bin` symlinking, and `.desktop` generation.

---

## Key Features

- **Explore & Search:** Unified search bar with per-source filter chips (`All`, `Pacman`, `AUR`, `Chaotic-AUR`, `Flatpak`, `Snap`) and 1-click Install/Remove.
- **Installed Manager:** View all installed packages and locally integrated apps with filtering and bulk uninstall.
- **Local Installer (Drag & Drop):** Drop `.AppImage` or `.tar.*` archives to auto-extract icons, configure metadata, and register KDE Application Menu launchers (`update-desktop-database` + `kbuildsycoca6`).
- **Updates Center:** Aggregates available updates across all sources and enforces Arch's full-system upgrade rule (`pacman -Syu`, never partial upgrades).
- **Live Console Output Drawer:** Collapsible bottom terminal streaming real-time `stdout`/`stderr` with ANSI color stripping, copy-to-clipboard, and auto-scroll.
- **Material 3 Customization:** Dark/Light/System theme modes, dynamic accent seed colors (default Arch Blue `#1793D1`), and `Noto Sans` + `JetBrains Mono` typography.

---

## Safety & Privilege Model

- **Never runs as root:** The GUI runs as your regular user.
- **Native Polkit (`pkexec`):** Only privileged operations (`pacman`, `snap`, Chaotic-AUR setup) invoke `pkexec` so KDE Polkit prompts natively.
- **Unprivileged by default:** AUR builds (`paru`/`yay`), Flatpak (`--user`), AppImages, and Tarballs never use `pkexec`.
- **No partial upgrades:** Package installs use `pacman -S`, and system updates always run `pacman -Syu`.

---

## Project Structure

```text
lib/
├── core/
│   ├── models/package_item.dart         # Unified PackageItem, UpdateItem & LocalAppRecord models
│   ├── services/
│   │   ├── local_app_store.dart         # ~/.local/share/pkgbay/local_apps.json persistence
│   │   ├── settings_service.dart        # Persisted user preferences
│   │   └── shell_service.dart           # Process.start, pkexec wrapper, ANSI stripping
│   ├── theme/app_theme.dart             # Material 3 ThemeData + Noto Sans + accent presets
│   └── utils/desktop_entry_helper.dart  # .desktop generator & KDE desktop DB refresh
├── features/
│   ├── appimage/                        # AppImage extraction, integration & GitHub updates
│   ├── explore/                         # Unified search UI & PackageRepository
│   ├── flatpak/                         # Flatpak CLI integration
│   ├── installed/                       # Installed packages & bulk removal UI
│   ├── local_installer/                 # Drag & drop installer UI
│   ├── pacman_aur/                      # Pacman, Chaotic-AUR & AUR RPC v5 integration
│   ├── settings/                        # Settings UI & Chaotic-AUR setup
│   ├── snap/                            # Snap CLI integration
│   ├── tarball/                         # Archive extraction & icon/binary heuristics
│   └── updates/                         # Unified update aggregator & UI
├── shared/widgets/
│   ├── live_console_drawer.dart         # Real-time collapsible terminal drawer
│   ├── local_icon_image*.dart           # Platform-safe local icon renderer
│   └── package_card.dart                # Package card & details dialog
└── main.dart                            # Responsive sidebar shell & app entry point
```

---

## Getting Started (Arch Linux)

### Prerequisites
- Flutter SDK (`>= 3.22.0`) & Dart (`>= 3.4.0`)
- Linux desktop build dependencies (`clang`, `cmake`, `ninja`, `pkgconf`, `gtk3`)
- Optional backends depending on what you use: `paru` or `yay`, `flatpak`, `snapd`, `pacman-contrib` (`checkupdates`)

### Run Locally
```bash
# 1. Generate the Linux runner (first time only)
flutter create --platforms=linux .

# 2. Fetch dependencies
flutter pub get

# 3. Launch PkgBay
flutter run -d linux
```

### Build Release Binary
```bash
flutter build linux --release
```

### Run Tests
```bash
flutter test
```
