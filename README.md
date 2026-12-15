# ArchDeck

**All-in-one Unified Package & Application Manager for Arch Linux / KDE Plasma** — built with **Qt 6, Kirigami, C++20, KDE Frameworks 6, and `libalpm`**.

> Looking for the previous Flutter codebase? It is preserved on the `legacy-flutter` branch.

---

## Features

### Unified Package Management
- **Explore & Search:** Search across **Pacman** (direct `libalpm` sync DB), **AUR** (`yay` / `paru`), and **Flatpak** from one place with source filters.
- **Installed Manager:** View and filter installed Pacman, Flatpak, and AppImage packages with version and size details.
- **Dependency-Aware Removal:** Automatically checks `libalpm` reverse dependencies (`requiredBy`) before removing a Pacman/AUR package and warns if other packages depend on it.
- **Package Details Sheet:** Click any package card to inspect **Dependencies**, **Required By**, **Installed Files**, upstream URL, and **AUR `PKGBUILD`** preview.

### Updates & Arch News
- **Unified Updates:** Check and upgrade pending updates across **Pacman**, **AUR**, **Flatpak**, and **Firmware** (`fwupdmgr` / LVFS).
- **Arch News Alert:** Fetches the latest feed from `archlinux.org/feeds/news/` and displays an inline banner on the Updates page before you run a system upgrade.

### Local Package Installer & KDE Widgets
- **Drag-and-Drop / File Browser Installer:**
  - **`.pkg.tar.zst` / `.pkg.tar.xz` / `.pkg.tar.gz`:** Installs directly via `pacman -U` (reviewed in the embedded terminal).
  - **`.AppImage`:** Copies to `~/Applications`, marks executable, and creates a `.desktop` launcher entry.
  - **`.plasmoid`:** Installs KDE Plasma widgets via `kpackagetool6`.
  - **`.tar.gz` / `.tar.xz` / `.tar.zst` / `.tgz`:** Extracts archives into managed directories under `~/.local/opt/archdeck/`. The Installed page can remove these archives. ArchDeck creates a menu launcher when it can identify one entry point from AppRun, the included desktop entry, or a single executable.
- **KDE Plasma Widgets Manager:** Lists installed Plasma Applets via `KPackage` and lets you install or remove `.plasmoid` widgets.

### System Maintenance & Security
- **System Health Summary:** Displays orphan package count, `/var/cache/pacman/pkg` size, failed `systemd` units, `/var/lib/pacman/db.lck` status, and pending `.pacnew`/`.pacsave` files.
- **One-Click Maintenance (Polkit / `KAuth`):**
  - Clean package cache (`paccache -rk2`)
  - Remove orphan packages (`pacman -Qtdq` → `pacman -Rs`)
  - Refresh Pacman keyring (`pacman-key --refresh-keys`)
  - **Mirrorlist Optimizer:** Rank the 10 fastest HTTPS mirrors using `reflector`
  - **`.pacnew` / `.pacsave` Merge:** Lists pending config files in `/etc` and launches `kdiff3`, `meld`, or `kate` to diff/merge them
- **Security Audit:** Checks firewall status (`firewalld` / `ufw`) and scans for vulnerable packages with `arch-audit`.

### Native KDE Plasma Experience
- **100% Native Look & Live Theming:** Built with Kirigami + `org.kde.desktop` (`qqc2-desktop-style`), automatically following Breeze Light/Dark, accent colors, fonts, icons, and Wayland scaling in real time.
- **KWin Blur:** Translucent window & sidebar background with `KWindowEffects::enableBlurBehind`.
- **Native Polkit (`KAuth`) Escalation:** Maintenance uses KDE authorization. Pacman displays its transaction and authentication prompts in ArchDeck’s embedded terminal.
- **Live Console Drawer & Error Logs:** Expandable bottom console streaming real-time command output (with Clear), plus a dedicated Error Logs page for failed tasks.
- **KDE System Tray (`KStatusNotifierItem`):** Minimize to tray and restore anytime.

---

## Installation (Recommended)

Download the latest `.pkg.tar.zst` package from [GitHub Releases](https://github.com/sadid56/ArchDeck/releases) and install it with `pacman` (all runtime dependencies are resolved automatically):

```bash
sudo pacman -U archdeck-*.pkg.tar.zst
```

---

## Building from Source (Arch Linux)

### Build & Runtime Dependencies

```bash
sudo pacman -S --needed \
  base-devel cmake extra-cmake-modules pkgconf \
  qt6-base qt6-declarative qt6-svg \
  kirigami kcoreaddons ki18n kpackage kauth kstatusnotifieritem kwindowsystem qqc2-desktop-style \
  pacman pacman-contrib qtermwidget polkit-kde-agent
```

### Optional Dependencies

- `yay` or `paru` — AUR search, install, update, and `PKGBUILD` preview
- `flatpak` — Flatpak app support
- `fwupd` — LVFS firmware updates
- `squashfs-tools` — optional icon extraction from Type 2 AppImages. ArchDeck reads the embedded icon without launching the application.
- `reflector` — Fastest mirrorlist ranking
- `arch-audit` — CVE vulnerability scanning
- `kdiff3`, `meld`, or `kate` — `.pacnew` / `.pacsave` config diffing

### Build & Install (CMake)

```bash
cmake -B build -S . -DCMAKE_BUILD_TYPE=Release -DCMAKE_INSTALL_PREFIX=/usr
cmake --build build -j"$(nproc)"
sudo cmake --install build
```

### Build & Install (Arch `PKGBUILD`)

```bash
cd packaging/arch
makepkg -si
```

---
