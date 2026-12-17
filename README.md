# ArchDeck

An Arch Linux diagnostics, package and maintenance application built with Rust, Tauri 2, React and TypeScript. The layout, UI components and theme tokens follow HyperDisk. ArchDeck targets Arch Linux without requiring a specific desktop environment.

## Install

Download the package from [GitHub Releases](https://github.com/sadid56/ArchDeck/releases). In the download directory run

```sh
sudo pacman -U "./archdeck-git-<version>-1-x86_64.pkg.tar.zst"
```

Replace `<version>` with the release number. Launch `archdeck` as your regular desktop user. Run `archdeck --version` to check the build. Older releases use the Qt interface.

## Lightweight tray

Enable **Close to lightweight tray** in Settings. Closing the main window releases the WebView and its React state. Ordinary window minimization keeps the UI loaded. A pending confirmation or running transaction must finish or be dismissed before closing. Use **Open ArchDeck** in the tray or launch ArchDeck again in the same D-Bus session to reopen Overview. **Quit** stops the app.

**Start in lightweight tray at login** and `archdeck --tray` start without creating a window. Open the UI once after upgrading to sync your existing settings. Optional Pacman checks run in Rust at the selected interval, even without a window. A changed nonzero count triggers an in-app toast or a desktop notification via libnotify. The tray menu also shows the last check status. Desktop notifications and tray visibility depend on your desktop session.

## System Doctor

Overview summarizes the same diagnostic results as System Doctor. Open a finding for evidence, what to check next and available actions. The default scan uses local data. **Run full scan** adds package file checks, broken links, rebuild candidates and an online advisory lookup. Unavailable tools and incomplete checks are shown separately from passed checks.

- **System integrity** checks the Pacman database, transaction boundaries, package files, keyring files and upgrade exclusions.
- **Kernel & Drivers** compares the running release against packaged module trees and inspects headers, DKMS status and visible boot warnings.
- **Services** lists failed system units. Inspect the journal and confirm before restarting a failed service. ArchDeck checks the failed list again afterward.
- **Configuration** inspects readable paths for pending merges and runs fstab verification.
- **Backup & Recovery** lists and creates snapshots with an existing Snapper root configuration. It also saves explicitly installed repository package names under the user data directory. Review missing names before reinstalling current versions. This does not restore personal files, exact versions or the entire filesystem.
- **History** reads recent Pacman changes and stores the last 200 ArchDeck actions locally. **System Logs** shows up to 100 visible errors from the current boot.

Root storage or inode usage of 90% triggers a warning and 100% triggers a critical finding. A missing tool, inaccessible journal or failed probe cannot establish that a system is healthy.

## Package management

- **Overview** shows the installed Pacman count, first configured cache directory size, orphan count and failed systemd units.
- **Explore** searches configured repositories by name and description. AUR search uses the RPC API. Select a row to inspect package information or a PKGBUILD.
- **Installed** lists Pacman packages, local installations and user/system Flatpaks. Pacman provides versions, installation reasons, sizes, files and reverse dependencies. Foreign packages stay marked Foreign unless you enable AUR matching in Settings. Matching sends foreign names to the AUR and indicates a name match, not verified origin.
- **Updates** shows Arch news and separate checks for system packages, the chosen AUR helper, Flatpak and firmware. Pacman upgrades use a full system upgrade. Read any manual intervention notices before continuing.
- **Local installer** accepts Pacman packages, AppImages and tar archives. AppImages replace same-name files under `~/Applications`. Archives use a staging directory under `~/.local/opt/archdeck`. A launcher is created when a single executable, AppRun or desktop entry can be resolved. Only install files you trust.
- **Maintenance** covers orphan removal, cache retention, journal cleanup, keyring refresh, and mirror ranking. The configuration scan only covers readable paths in /etc.
- **Security** shows firewall service status and runs arch-audit. The terminal streams interactive prompts and output. Error logs are kept for the current session.

The UI runs without root privileges. The backend constructs program arguments for supported operations, serializes transactions and uses sudo for privileged Pacman and maintenance operations. Review terminal prompts before accepting changes. AUR builds run under your own user account.

## Build on Arch

```sh
sudo pacman -S --needed base-devel git rust nodejs pnpm webkit2gtk-4.1 \
  libappindicator-gtk3 librsvg gtk3 pacman-contrib sudo libnotify xdg-utils
pnpm install --frozen-lockfile
pnpm tauri:dev
```

For a production executable run `pnpm build` then `cargo build --manifest-path core/Cargo.toml --release --locked`. The binary is under `core/target/release/archdeck`.

To make a package from the current checkout, run as a regular user from the repository root

```sh
export ARCHDECK_SOURCE_DIR="$PWD"
cd packaging/arch
makepkg -sf --check
```

Optional integrations are listed in [PKGBUILD](packaging/arch/PKGBUILD). Install yay or paru and select it in Settings for AUR transactions. Desktop settings are saved independently of the old Qt preferences.

## Development

- `src/components/ui`, `src/layout` and `src/index.css` hold the shared controls, navigation and visual tokens.
- `src/pages` and `src/features` use TanStack Query and Tauri commands. The terminal uses xterm.js and a native PTY.
- `core/src/commands` exposes IPC. `core/src/services` contains Arch providers and transaction planning. Pacman queries use the system CLI with a fixed locale. No bundled package database or cross-platform provider layer is required.

```sh
pnpm build
pnpm format:check
pnpm lint
cargo test --locked --manifest-path core/Cargo.toml
pnpm exec playwright install chromium
pnpm exec playwright test
```

Run `pnpm lint:fix` for automatic Oxlint fixes and `pnpm format` to apply Prettier. `pnpm lint` runs Oxlint, TypeScript and Rust Clippy.

Playwright uses mocked IPC. Arch tests compare package names, versions and catalog counts against the installed Pacman database. The package smoke test launches the staged binary in Xvfb and checks the frontend inventory count against pacman. It requires dbus, xorg-server-xvfb and xorg-xauth.

The GitHub workflow tests pull requests and main. Main publishes the tested package after both jobs pass. Manual main runs accept patch, minor and major bumps. The version in package.json is the minimum release version.
