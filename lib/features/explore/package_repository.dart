import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/models/package_item.dart';
import '../../core/services/local_app_store.dart';
import '../../core/services/settings_service.dart';
import '../flatpak/flatpak_service.dart';
import '../pacman_aur/pacman_aur_service.dart';
import '../snap/snap_service.dart';

enum SearchSourceFilter { all, pacman, aur, chaoticAur, flatpak, snap }

/// Unified repository aggregating search, installed listing, install, and
/// removal across Pacman, AUR, Chaotic-AUR, Flatpak, Snap, AppImage, and Tarball.
class PackageRepository {
  PackageRepository({
    required this.pacmanAur,
    required this.flatpak,
    required this.snap,
    required this.localStore,
    required this.settings,
  });

  final PacmanAurService pacmanAur;
  final FlatpakService flatpak;
  final SnapService snap;
  final LocalAppStore localStore;
  final AppSettings settings;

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
        return (await pacmanAur.installAur(item.name, settings.aurHelper)) == 0;
      case PackageSource.flatpak:
        return (await flatpak.install(
              item.id,
              remote: item.repository ?? 'flathub',
            )) ==
            0;
      case PackageSource.snap:
        return (await snap.install(item.name, classic: item.isClassic)) == 0;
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
    localStore: ref.watch(localAppStoreProvider),
    settings: ref.watch(settingsProvider),
  );
});
