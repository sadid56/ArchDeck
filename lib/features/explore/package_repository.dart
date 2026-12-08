import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/models/package_item.dart';
import '../../core/services/local_app_store.dart';
import '../../core/services/settings_service.dart';
import '../../core/services/shell_service.dart';
import '../flatpak/flatpak_service.dart';
import '../kde_widgets/kde_widgets_service.dart';
import '../pacman_aur/pacman_aur_service.dart';
import '../snap/snap_service.dart';

enum SearchSourceFilter { all, pacman, aur, chaoticAur, flatpak, snap }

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
    required this.settings,
    required this.shell,
  });

  final PacmanAurService pacmanAur;
  final FlatpakService flatpak;
  final SnapService snap;
  final KdeWidgetsService kdeWidgets;
  final LocalAppStore localStore;
  final AppSettings settings;
  final ShellService shell;

  Future<List<PackageItem>> search(
    String query, {
    SearchSourceFilter filter = SearchSourceFilter.all,
  }) async {
    if (query.trim().isEmpty) return [];

    final futures = <Future<List<PackageItem>>>[];
    if (filter == SearchSourceFilter.all ||
        filter == SearchSourceFilter.pacman) {
      futures.add(pacmanAur.searchPacman(query));
    }
    if (filter == SearchSourceFilter.all || filter == SearchSourceFilter.aur) {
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

    return combined;
  }

  Future<List<PackageItem>> listAllInstalled() async {
    final results = await Future.wait([
      pacmanAur.listInstalledPackages(),
      flatpak.listInstalled(),
      snap.listInstalled(),
      localStore.loadAll().then((list) => list.map((e) => e.toPackageItem()).toList()),
    ]);
    return results.expand((e) => e).toList();
  }

  Future<bool> install(PackageItem item) async {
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

  Future<bool> remove(PackageItem item) async {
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
    settings: ref.watch(settingsProvider),
    shell: ref.watch(shellServiceProvider.notifier),
  );
});
