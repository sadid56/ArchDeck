<div align="center">
  <img src="assets/icon/archdeck_icon.png" alt="ArchDeck Logo" width="84" height="84" />
  <h1>ArchDeck</h1>
  <p>Unified Package &amp; Application Manager for Arch Linux &amp; KDE Plasma</p>
</div>

---

## Supported Formats

- **Pacman** — Official Arch repositories (`pacman -S`, full `pacman -Syu` via `pkexec`)
- **AUR** — AUR RPC v5 search & non-root builds via `paru` or `yay`
- **Chaotic-AUR** — Pre-built AUR binary repository with 1-click setup
- **Flatpak** — User-scoped (`--user`) Flathub apps
- **Snap** — Snapcraft packages (with automatic `--classic` support)
- **AppImage** — Drag-and-drop integration, icon extraction, `.desktop` generation, and GitHub updates
- **Tarballs** — `.tar.gz`, `.tar.xz`, `.tar.zst`, `.tar.bz2` extraction with binary/icon detection and `.desktop` launchers

## Features

- Unified search, installed manager (with bulk removal), and update center
- Drag-and-drop local installer for AppImages and Tarballs
- Real-time collapsible console output drawer
- Material 3 UI with Dark/Light/System modes and dynamic accent colors

## Getting Started (Arch Linux)

Install the Linux desktop build dependencies:

```bash
sudo pacman -S --needed clang cmake ninja pkgconf gtk3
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
