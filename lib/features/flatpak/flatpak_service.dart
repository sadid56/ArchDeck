import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/models/package_item.dart';
import '../../core/services/shell_service.dart';

class FlatpakService {
  FlatpakService(this._shell);

  final ShellService _shell;

  Future<bool> isAvailable() => _shell.commandExists('flatpak');

  /// Lists installed Flatpak applications.
  Future<List<PackageItem>> listInstalled() async {
    if (!await isAvailable()) return [];
    final res = await _shell.runCapture('flatpak', [
      'list',
      '--app',
      '--columns=name,application,version,origin,description,size',
    ]);
    if (res.exitCode != 0) return [];

    final items = <PackageItem>[];
    for (final line in (res.stdout as String).split('\n')) {
      if (line.trim().isEmpty) continue;
      final cols = line.split('\t');
      if (cols.length < 2) continue;
      final name = cols[0].trim();
      final appId = cols[1].trim();
      final version = cols.length > 2 ? cols[2].trim() : '';
      final origin = cols.length > 3 ? cols[3].trim() : 'flathub';
      final desc = cols.length > 4 ? cols[4].trim() : '';
      final size = cols.length > 5 ? cols[5].trim() : '';

      items.add(
        PackageItem(
          id: appId,
          name: name.isNotEmpty ? name : appId,
          version: version,
          description: desc.isNotEmpty ? desc : appId,
          source: PackageSource.flatpak,
          isInstalled: true,
          repository: origin,
          installedSize: size.isNotEmpty ? size : null,
        ),
      );
    }
    return items;
  }

  /// Lists available Flatpak applications from configured remotes.
  Future<List<PackageItem>> listAvailable({int limit = 24}) async {
    if (!await isAvailable()) return [];
    final installed = await listInstalled();
    final installedIds = installed.map((e) => e.id).toSet();

    final res = await _shell.runCapture('flatpak', [
      'remote-ls',
      '--app',
      '--columns=name,application,version,origin,description',
    ]);
    if (res.exitCode != 0) return [];

    final items = <PackageItem>[];
    for (final line in (res.stdout as String).split('\n')) {
      if (line.trim().isEmpty) continue;
      final cols = line.split('\t');
      if (cols.length < 2) continue;
      final name = cols[0].trim();
      final appId = cols[1].trim();
      if (appId.isEmpty || appId == 'Application ID') continue;
      final version = cols.length > 2 ? cols[2].trim() : '';
      final origin = cols.length > 3 ? cols[3].trim() : 'flathub';
      final desc = cols.length > 4 ? cols[4].trim() : '';

      items.add(
        PackageItem(
          id: appId,
          name: name.isNotEmpty ? name : appId,
          version: version,
          description: desc.isNotEmpty ? desc : appId,
          source: PackageSource.flatpak,
          isInstalled: installedIds.contains(appId),
          repository: origin,
        ),
      );
      if (items.length >= limit) break;
    }
    return items;
  }

  /// Searches Flathub / configured remotes via `flatpak search`.
  Future<List<PackageItem>> search(String query) async {
    if (query.trim().isEmpty || !await isAvailable()) return [];

    final installed = await listInstalled();
    final installedIds = installed.map((e) => e.id).toSet();

    final res = await _shell.runCapture('flatpak', [
      'search',
      '--columns=name,description,application,version,remotes',
      query.trim(),
    ]);
    if (res.exitCode != 0) return [];

    final items = <PackageItem>[];
    for (final line in (res.stdout as String).split('\n')) {
      if (line.trim().isEmpty) continue;
      final cols = line.split('\t');
      if (cols.length < 3) continue;
      final name = cols[0].trim();
      final desc = cols[1].trim();
      final appId = cols[2].trim();
      final version = cols.length > 3 ? cols[3].trim() : '';
      final remote = cols.length > 4 ? cols[4].trim() : 'flathub';

      // Skip header if flatpak emits one
      if (appId == 'Application ID' || appId.isEmpty) continue;

      items.add(
        PackageItem(
          id: appId,
          name: name,
          version: version,
          description: desc,
          source: PackageSource.flatpak,
          isInstalled: installedIds.contains(appId),
          repository: remote.split(',').first.trim(),
        ),
      );
    }
    return items;
  }

  /// Installs a Flatpak app in `--user` scope (no pkexec needed).
  Future<int> install(String appId, {String remote = 'flathub'}) {
    return _shell.runStreaming(
      'flatpak',
      ['install', '--user', '-y', remote, appId],
      usePkexec: false,
      label: 'Installing $appId (Flatpak)',
    );
  }

  /// Uninstalls a Flatpak app (no pkexec needed).
  Future<int> remove(String appId) {
    return _shell.runStreaming(
      'flatpak',
      ['uninstall', '-y', appId],
      usePkexec: false,
      label: 'Removing $appId (Flatpak)',
    );
  }

  /// Checks available Flatpak updates.
  Future<List<UpdateItem>> checkUpdates() async {
    if (!await isAvailable()) return [];
    final res = await _shell.runCapture('flatpak', [
      'remote-ls',
      '--updates',
      '--app',
      '--columns=name,application,version,origin',
    ]);
    if (res.exitCode != 0) return [];

    final updates = <UpdateItem>[];
    for (final line in (res.stdout as String).split('\n')) {
      if (line.trim().isEmpty) continue;
      final cols = line.split('\t');
      if (cols.length < 2) continue;
      final name = cols[0].trim();
      final appId = cols[1].trim();
      final newVer = cols.length > 2 ? cols[2].trim() : 'latest';
      final origin = cols.length > 3 ? cols[3].trim() : 'flathub';

      updates.add(
        UpdateItem(
          id: appId,
          name: name,
          currentVersion: 'installed',
          newVersion: newVer,
          source: PackageSource.flatpak,
          repository: origin,
        ),
      );
    }
    return updates;
  }

  /// Updates all installed Flatpak apps.
  Future<int> updateAll() {
    return _shell.runStreaming(
      'flatpak',
      ['update', '-y'],
      usePkexec: false,
      label: 'Updating Flatpak applications',
    );
  }
}

final flatpakServiceProvider = Provider<FlatpakService>((ref) {
  return FlatpakService(ref.watch(shellServiceProvider.notifier));
});
