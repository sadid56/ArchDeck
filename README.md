# ArchDeck

An all-in-one Arch Linux system, package, and maintenance desktop app built with Rust, Tauri 2, React and TypeScript. The layout, UI components and theme tokens follow HyperDisk. ArchDeck targets Arch Linux without requiring a specific desktop environment.

## Install

Download the package from [GitHub Releases](https://github.com/sadid56/ArchDeck/releases). In the download directory run

```sh
sudo pacman -U "./archdeck-<version>-1-x86_64.pkg.tar.zst"
```

Replace `<version>` with the release number. Launch `archdeck` as your regular desktop user. Run `archdeck --version` to check the build. Older releases use the Qt interface.

## Lightweight tray

Enable **Close to lightweight tray** in Settings. Closing the main window releases the WebView and its React state. Ordinary window minimization keeps the UI loaded. A pending confirmation or running transaction must finish or be dismissed before closing. Use **Open ArchDeck** in the tray or launch ArchDeck again in the same D-Bus session to reopen Overview. **Quit** stops the app.

**Start in lightweight tray at login** and `archdeck --tray` start without creating a window. Open the UI once after upgrading to sync your existing settings. Optional Pacman checks run in Rust at the selected interval, even without a window. A changed nonzero count triggers an in-app toast or a desktop notification via libnotify. The tray menu also shows the last check status. Desktop notifications and tray visibility depend on your desktop session.

## System safety

- **Pacman lock recovery** is manual. A lock can mean an update is still running. Only proceed after an interrupted transaction when every package manager has stopped. In Maintenance, refresh after the five-minute minimum age, verify the displayed path and choose **Review lock**. Type `UNLOCK` to confirm. The privileged helper checks the same lock twice and stops on an active user, changed file or failed probe. The minimum age alone does not establish that a lock is stale. Keep other package tools closed until recovery finishes, then run **Verify package database**. Removing a lock does not repair an interrupted upgrade.

- **Configuration** backs up affected files under a private `/var/lib/archdeck-*` directory. The terminal displays the location. Pacman configuration and fstab have additional validation. Other application formats require manual review. A failed repository upgrade attempts to restore the configuration file only. Packages, keyring changes and synchronized databases may already have changed.
- **Security** distinguishes the systemd service state from live firewall rules. Use Live status for UFW. Deletion requires selecting a current numbered rule and confirming it in UFW. Verify management access before enabling a firewall.
- **Package actions** check for at least 512 MiB free on the Pacman root and primary cache filesystems before installing or upgrading. This minimum does not predict the transaction size. Inspect Pacman's estimates and check shared mounts and boot storage. Removal previews check protected packages and the running kernel.
- **Diagnostics** use Pacman's configured cache directories, database and log path. Standard Arch system paths and the trusted executable directory remain fixed. Custom mirror layouts require manual review. A failed or incomplete check does not establish system health.

## Package management

- **Overview** shows the installed Pacman count, combined configured cache size, orphan count and failed systemd units.
- **Explore** searches configured repositories by name and description. The default AUR selection comes from its newest packages feed. Search uses the RPC API. In All, exact native package names share a card. Official repositories take priority. Automatic prefers Chaotic-AUR over AUR when both are available. Choose a different source in package details or set a preference in Settings. Flatpaks stay separate. Select a row to inspect package information or a PKGBUILD.
- **Switch source** in Explore asks for confirmation before reinstalling an installed package from a different source. Direct installs and switches are recorded in `$XDG_DATA_HOME/archdeck/package-origins.json` (default `~/.local/share/archdeck/`). Missing or changed local package records show Unknown. Source preferences affect browsing and do not pin Pacman upgrades.
- **Installed** lists Pacman packages, local installations and user/system Flatpaks. Pacman provides versions, installation reasons, sizes, files and reverse dependencies. Foreign packages stay marked Foreign unless you enable AUR matching in Settings. Matching sends foreign names to the AUR and indicates a name match, not verified origin.
- **Updates** shows Arch news and separate checks for system packages, the chosen AUR helper, Flatpak and firmware. Update all performs a full Pacman upgrade before AUR-only updates. Matching native updates count once. Source warnings use the current local repository index and can miss changes introduced by the next sync. Read any manual intervention notices before continuing.
- **Local installer** accepts Pacman packages, AppImages and tar archives. Only recorded, unchanged AppImages under `~/Applications` can be replaced or removed. Older or external installations are listed as external. Archive extraction accepts regular files, folders and contained relative symlinks, with limits of 4 GiB, 50,000 entries and a 512 MiB disk reserve. Archives use a staging directory under `~/.local/opt/archdeck`. A launcher is created when a single executable, AppRun or desktop entry can be resolved. Only install files you trust.
- **Maintenance** covers orphan removal, cache retention, journal cleanup, keyring refresh, and mirror ranking. The configuration scan only covers readable paths in /etc.
- **Security** shows firewall service status and runs arch-audit. The terminal streams interactive prompts and output. Error logs are kept for the current session.

The UI runs without root privileges. The backend constructs program arguments for supported operations, serializes transactions and uses sudo for privileged Pacman and maintenance operations. Review terminal prompts before accepting changes. AUR builds run under your own user account.

## Build on Arch

```sh
sudo pacman -S --needed base-devel git rust nodejs pnpm webkit2gtk-4.1 \
  libappindicator-gtk3 librsvg gtk3 pacman-contrib python util-linux psmisc sudo libnotify xdg-utils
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
