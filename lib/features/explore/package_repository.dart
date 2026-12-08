import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/models/package_item.dart';
import '../../core/services/app_icon_resolver.dart';
import '../../core/services/local_app_store.dart';
import '../../core/services/settings_service.dart';
import '../../core/services/shell_service.dart';
import '../flatpak/flatpak_service.dart';
import '../kde_widgets/kde_widgets_service.dart';
import '../pacman_aur/pacman_aur_service.dart';
import '../snap/snap_service.dart';

enum SearchSourceFilter { all, pacman, aur, chaoticAur, flatpak, snap }

enum ExploreCategory {
  all,
  internet,
  media,
  graphics,
  development,
  gaming,
  utilities;

  String get label {
    switch (this) {
      case ExploreCategory.all:
        return 'Featured';
      case ExploreCategory.internet:
        return 'Internet';
      case ExploreCategory.media:
        return 'Multimedia';
      case ExploreCategory.graphics:
        return 'Graphics';
      case ExploreCategory.development:
        return 'Development';
      case ExploreCategory.gaming:
        return 'Gaming';
      case ExploreCategory.utilities:
        return 'Utilities';
    }
  }
}

class AvailableBackends {
  const AvailableBackends({
    required this.hasPacman,
    required this.hasParu,
    required this.hasYay,
    required this.hasChaoticAur,
    required this.hasFlatpak,
    required this.hasSnap,
  });

  final bool hasPacman;
  final bool hasParu;
  final bool hasYay;
  final bool hasChaoticAur;
  final bool hasFlatpak;
  final bool hasSnap;

  bool get hasAnyAurHelper => hasParu || hasYay;
  bool get hasBothAurHelpers => hasParu && hasYay;
}

final availableBackendsProvider = FutureProvider<AvailableBackends>((ref) async {
  final shell = ref.watch(shellServiceProvider.notifier);
  final pacmanAur = ref.watch(pacmanAurServiceProvider);
  final results = await Future.wait([
    shell.commandExists('pacman'),
    shell.commandExists('paru'),
    shell.commandExists('yay'),
    pacmanAur.isChaoticAurEnabled(),
    shell.commandExists('flatpak'),
    shell.commandExists('snap'),
  ]);
  return AvailableBackends(
    hasPacman: results[0],
    hasParu: results[1],
    hasYay: results[2],
    hasChaoticAur: results[3],
    hasFlatpak: results[4],
    hasSnap: results[5],
  );
});

/// Unified repository aggregating search, installed listing, install, and
/// removal across Pacman, AUR, Chaotic-AUR, Flatpak, Snap, AppImage, and Tarball.
class PackageRepository {
  PackageRepository({
    required this.pacmanAur,
    required this.flatpak,
    required this.snap,
    required this.kdeWidgets,
    required this.localStore,
    required this.iconResolver,
    required this.settings,
    required this.shell,
  });

  final PacmanAurService pacmanAur;
  final FlatpakService flatpak;
  final SnapService snap;
  final KdeWidgetsService kdeWidgets;
  final LocalAppStore localStore;
  final AppIconResolver iconResolver;
  final AppSettings settings;
  final ShellService shell;

  static const Map<ExploreCategory, List<String>> _featuredPacmanByCategory = {
    ExploreCategory.all: [
      'firefox',
      'vlc',
      'gimp',
      'obs-studio',
      'blender',
      'kdenlive',
      'krita',
      'inkscape',
      'libreoffice-fresh',
      'thunderbird',
      'telegram-desktop',
      'discord',
      'steam',
      'bitwarden',
      'neovim',
      'kitty',
      'btop',
      'qbittorrent',
      'flameshot',
      'gparted',
    ],
    ExploreCategory.internet: [
      'firefox',
      'chromium',
      'thunderbird',
      'telegram-desktop',
      'discord',
      'qbittorrent',
      'filezilla',
      'signal-desktop',
    ],
    ExploreCategory.media: [
      'vlc',
      'mpv',
      'obs-studio',
      'kdenlive',
      'audacity',
      'handbrake',
      'elisa',
      'rhythmbox',
    ],
    ExploreCategory.graphics: [
      'gimp',
      'krita',
      'inkscape',
      'blender',
      'darktable',
      'gwenview',
      'flameshot',
      'digikam',
    ],
    ExploreCategory.development: [
      'neovim',
      'kitty',
      'alacritty',
      'kate',
      'git',
      'docker',
      'meld',
      'dbeaver',
      'zed',
    ],
    ExploreCategory.gaming: [
      'steam',
      'lutris',
      'mangohud',
      'gamemode',
      'wine',
      'retroarch',
    ],
    ExploreCategory.utilities: [
      'btop',
      'fastfetch',
      'gparted',
      'bitwarden',
      'keepassxc',
      'ark',
      'btrfs-assistant',
      'partitionmanager',
    ],
  };

  static const Map<ExploreCategory, List<String>> _featuredAurByCategory = {
    ExploreCategory.all: [
      'visual-studio-code-bin',
      'google-chrome',
      'spotify',
      'vesktop-bin',
      'brave-bin',
      'heroic-games-launcher-bin',
      'timeshift',
      'paru',
    ],
    ExploreCategory.internet: [
      'google-chrome',
      'brave-bin',
      'vesktop-bin',
      'zen-browser-bin',
    ],
    ExploreCategory.media: [
      'spotify',
      'stremio',
      'freetube-bin',
    ],
    ExploreCategory.graphics: [
      'upscayl-bin',
      'figma-linux',
    ],
    ExploreCategory.development: [
      'visual-studio-code-bin',
      'cursor-bin',
      'postman-bin',
      'bruno-bin',
    ],
    ExploreCategory.gaming: [
      'heroic-games-launcher-bin',
      'protonup-qt',
      'prismlauncher',
    ],
    ExploreCategory.utilities: [
      'timeshift',
      'balena-etcher',
      'localsend-bin',
    ],
  };

  Future<bool> _hasAnyAurHelper() async {
    final results = await Future.wait([
      shell.commandExists('paru'),
      shell.commandExists('yay'),
    ]);
    return results[0] || results[1];
  }

  /// Returns curated / discoverable packages for the Explore landing view.
  Future<List<PackageItem>> featured({
    SearchSourceFilter filter = SearchSourceFilter.all,
    ExploreCategory category = ExploreCategory.all,
  }) async {
    final pacmanNames =
        _featuredPacmanByCategory[category] ?? const <String>[];
    final aurNames = _featuredAurByCategory[category] ?? const <String>[];
    final includeAur = filter == SearchSourceFilter.aur ||
        (filter == SearchSourceFilter.all && await _hasAnyAurHelper());

    final futures = <Future<List<PackageItem>>>[];
    if (filter == SearchSourceFilter.all ||
        filter == SearchSourceFilter.pacman) {
      futures.add(pacmanAur.searchPacmanExactNames(pacmanNames));
    }
    if (filter == SearchSourceFilter.all ||
        filter == SearchSourceFilter.chaoticAur) {
      futures.add(
        pacmanAur.searchPacmanExactNames(
          [...pacmanNames, ...aurNames],
          onlyChaoticAur: true,
        ),
      );
    }
    if (includeAur) {
      futures.add(pacmanAur.fetchAurInfo(aurNames));
    }
    if (filter == SearchSourceFilter.all ||
        filter == SearchSourceFilter.flatpak) {
      futures.add(flatpak.listAvailable(limit: 24));
    }
    if (filter == SearchSourceFilter.snap) {
      final snapQuery = category == ExploreCategory.all
          ? 'code'
          : category.name;
      futures.add(snap.search(snapQuery));
    }

    final lists = await Future.wait(futures);
    final combined = lists.expand((e) => e).toList();
    final withSizes = await pacmanAur.enrichPacmanSizes(combined);
    return iconResolver.resolveForPackages(withSizes);
  }

  Future<List<PackageItem>> search(
    String query, {
    SearchSourceFilter filter = SearchSourceFilter.all,
  }) async {
    if (query.trim().isEmpty) return [];

    final includeAur = filter == SearchSourceFilter.aur ||
        (filter == SearchSourceFilter.all && await _hasAnyAurHelper());

    final futures = <Future<List<PackageItem>>>[];
    if (filter == SearchSourceFilter.all ||
        filter == SearchSourceFilter.pacman) {
      futures.add(pacmanAur.searchPacman(query));
    }
    if (includeAur) {
      futures.add(pacmanAur.searchAur(query));
    }
    if (filter == SearchSourceFilter.all ||
        filter == SearchSourceFilter.chaoticAur) {
      futures.add(pacmanAur.searchChaoticAur(query));
    }
    if (filter == SearchSourceFilter.all ||
        filter == SearchSourceFilter.flatpak) {
      futures.add(flatpak.search(query));
    }
    if (filter == SearchSourceFilter.all || filter == SearchSourceFilter.snap) {
      futures.add(snap.search(query));
    }

    final lists = await Future.wait(futures);
    final combined = lists.expand((e) => e).toList();

    // Prioritize exact name matches, then prefix matches
    final q = query.trim().toLowerCase();
    combined.sort((a, b) {
      final aExact = a.name.toLowerCase() == q ? 0 : 1;
      final bExact = b.name.toLowerCase() == q ? 0 : 1;
      if (aExact != bExact) return aExact.compareTo(bExact);
      final aStarts = a.name.toLowerCase().startsWith(q) ? 0 : 1;
      final bStarts = b.name.toLowerCase().startsWith(q) ? 0 : 1;
      return aStarts.compareTo(bStarts);
    });

    final withSizes = await pacmanAur.enrichPacmanSizes(combined);
    return iconResolver.resolveForPackages(withSizes);
  }

  Future<List<PackageItem>> listAllInstalled() async {
    final results = await Future.wait([
      pacmanAur.listInstalledPackages(),
      flatpak.listInstalled(),
      snap.listInstalled(),
      localStore.loadAll().then((list) => list.map((e) => e.toPackageItem()).toList()),
    ]);
    final combined = results.expand((e) => e).toList();
    return iconResolver.resolveForPackages(combined);
  }

  Future<bool> install(PackageItem item) async {
    final ok = await _installInternal(item);
    if (ok) unawaited(iconResolver.refresh());
    return ok;
  }

  Future<bool> _installInternal(PackageItem item) async {
    switch (item.source) {
      case PackageSource.pacman:
        return (await pacmanAur.installPacman(item.name)) == 0;
      case PackageSource.chaoticAur:
        return (await pacmanAur.installPacman(item.name, isChaoticAur: true)) ==
            0;
      case PackageSource.aur:
        final preferred = settings.aurHelper;
        final preferredBin = preferred == AurHelper.paru ? 'paru' : 'yay';
        final fallback =
            preferred == AurHelper.paru ? AurHelper.yay : AurHelper.paru;
        final fallbackBin = fallback == AurHelper.paru ? 'paru' : 'yay';
        if (await shell.commandExists(preferredBin)) {
          return (await pacmanAur.installAur(item.name, preferred)) == 0;
        }
        if (await shell.commandExists(fallbackBin)) {
          shell.appendLog(
            '$preferredBin not found — falling back to $fallbackBin',
          );
          return (await pacmanAur.installAur(item.name, fallback)) == 0;
        }
        shell.appendLog(
          'Neither paru nor yay is installed. Install one to build AUR packages.',
          isError: true,
        );
        return false;
      case PackageSource.flatpak:
        return (await flatpak.install(
              item.id,
              remote: item.repository ?? 'flathub',
            )) ==
            0;
      case PackageSource.snap:
        return (await snap.install(item.name, classic: item.isClassic)) == 0;
      case PackageSource.kdeWidget:
      case PackageSource.firmware:
      case PackageSource.appImage:
      case PackageSource.tarball:
        return false;
    }
  }

  /// Checks dependency / conflict risk before removing [item].
  Future<RemovalRiskReport> checkRemovalRisk(PackageItem item) async {
    switch (item.source) {
      case PackageSource.pacman:
      case PackageSource.chaoticAur:
      case PackageSource.aur:
        return pacmanAur.checkRemovalRisk(item.name);
      case PackageSource.flatpak:
      case PackageSource.snap:
      case PackageSource.kdeWidget:
      case PackageSource.firmware:
      case PackageSource.appImage:
      case PackageSource.tarball:
        return const RemovalRiskReport(level: RemovalRiskLevel.low);
    }
  }

  Future<bool> remove(PackageItem item) async {
    final ok = await _removeInternal(item);
    if (ok) unawaited(iconResolver.refresh());
    return ok;
  }

  Future<bool> _removeInternal(PackageItem item) async {
    switch (item.source) {
      case PackageSource.pacman:
      case PackageSource.chaoticAur:
      case PackageSource.aur:
        return (await pacmanAur.removePackage(item.name)) == 0;
      case PackageSource.flatpak:
        return (await flatpak.remove(item.id)) == 0;
      case PackageSource.snap:
        return (await snap.remove(item.name)) == 0;
      case PackageSource.kdeWidget:
        return (await kdeWidgets.remove(item.id)) == 0;
      case PackageSource.firmware:
        return false;
      case PackageSource.appImage:
      case PackageSource.tarball:
        await localStore.remove(item.id);
        return true;
    }
  }
}

final packageRepositoryProvider = Provider<PackageRepository>((ref) {
  return PackageRepository(
    pacmanAur: ref.watch(pacmanAurServiceProvider),
    flatpak: ref.watch(flatpakServiceProvider),
    snap: ref.watch(snapServiceProvider),
    kdeWidgets: ref.watch(kdeWidgetsServiceProvider),
    localStore: ref.watch(localAppStoreProvider),
    iconResolver: ref.watch(appIconResolverProvider),
    settings: ref.watch(settingsProvider),
    shell: ref.watch(shellServiceProvider.notifier),
  );
});
