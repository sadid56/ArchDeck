import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/models/package_item.dart';
import '../../core/services/shell_service.dart';

class SnapService {
  SnapService(this._shell);

  final ShellService _shell;

  Future<bool> isAvailable() => _shell.commandExists('snap');

  /// Lists installed Snap packages via `snap list`.
  Future<List<PackageItem>> listInstalled() async {
    if (!await isAvailable()) return [];
    final res = await _shell.runCapture('snap', ['list']);
    if (res.exitCode != 0) return [];

    final lines = (res.stdout as String).split('\n');
    final items = <PackageItem>[];
    final rowRegex = RegExp(r'^(\S+)\s+(\S+)\s+(\S+)\s+(\S+)\s+(\S+)\s*(.*)$');

    for (final line in lines) {
      final trimmed = line.trim();
      if (trimmed.isEmpty || trimmed.startsWith('Name ')) continue;
      final m = rowRegex.firstMatch(trimmed);
      if (m == null) continue;

      final name = m.group(1)!;
      final version = m.group(2)!;
      final rev = m.group(3)!;
      final tracking = m.group(4)!;
      final publisher = m.group(5)!;
      final notes = m.group(6)?.trim() ?? '';

      // Skip base/snapd runtime snaps if desired, or keep all with clear metadata
      items.add(
        PackageItem(
          id: 'snap:$name',
          name: name,
          version: '$version (rev $rev)',
          description: 'Tracking: $tracking${notes.isNotEmpty && notes != '-' ? ' · $notes' : ''}',
          source: PackageSource.snap,
          isInstalled: true,
          repository: tracking,
          maintainer: publisher,
          isClassic: notes.contains('classic'),
        ),
      );
    }
    return items;
  }

  /// Searches Snapcraft store via `snap find <query>`.
  Future<List<PackageItem>> search(String query) async {
    if (query.trim().isEmpty || !await isAvailable()) return [];

    final installed = await listInstalled();
    final installedNames = installed.map((e) => e.name).toSet();

    final res = await _shell.runCapture('snap', ['find', query.trim()]);
    if (res.exitCode != 0) return [];

    final lines = (res.stdout as String).split('\n');
    final items = <PackageItem>[];
    final rowRegex = RegExp(r'^(\S+)\s+(\S+)\s+(\S+)\s+(\S+)\s+(.+)$');

    for (final line in lines) {
      final trimmed = line.trim();
      if (trimmed.isEmpty || trimmed.startsWith('Name ')) continue;
      final m = rowRegex.firstMatch(trimmed);
      if (m == null) continue;

      final name = m.group(1)!;
      final version = m.group(2)!;
      final publisher = m.group(3)!;
      final notes = m.group(4)!;
      final summary = m.group(5)!.trim();

      items.add(
        PackageItem(
          id: 'snap:$name',
          name: name,
          version: version,
          description: summary,
          source: PackageSource.snap,
          isInstalled: installedNames.contains(name),
          repository: 'snapcraft',
          maintainer: publisher,
          isClassic: notes.contains('classic'),
        ),
      );
    }
    return items;
  }

  /// Installs a Snap package via `pkexec snap install` (with `--classic` if needed).
  Future<int> install(String name, {bool classic = false}) {
    final args = ['install', if (classic) '--classic', name];
    return _shell.runStreaming(
      'snap',
      args,
      usePkexec: true,
      label: 'Installing $name (Snap${classic ? ' --classic' : ''})',
    );
  }

  /// Removes a Snap package via `pkexec snap remove`.
  Future<int> remove(String name) {
    return _shell.runStreaming(
      'snap',
      ['remove', name],
      usePkexec: true,
      label: 'Removing $name (Snap)',
    );
  }

  /// Checks available Snap updates via `snap refresh --list`.
  Future<List<UpdateItem>> checkUpdates() async {
    if (!await isAvailable()) return [];
    final res = await _shell.runCapture('snap', ['refresh', '--list']);
    if (res.exitCode != 0) return [];

    final stdout = (res.stdout as String).trim();
    if (stdout.isEmpty || stdout.contains('All snaps up to date')) return [];

    final updates = <UpdateItem>[];
    final rowRegex = RegExp(r'^(\S+)\s+(\S+)\s+(\S+)\s+(\S+)\s+(\S+)');

    for (final line in stdout.split('\n')) {
      final trimmed = line.trim();
      if (trimmed.isEmpty || trimmed.startsWith('Name ')) continue;
      final m = rowRegex.firstMatch(trimmed);
      if (m == null) continue;

      final name = m.group(1)!;
      final newVer = m.group(2)!;
      final rev = m.group(3)!;

      updates.add(
        UpdateItem(
          id: 'snap:$name',
          name: name,
          currentVersion: 'installed',
          newVersion: '$newVer (rev $rev)',
          source: PackageSource.snap,
          repository: 'snapcraft',
        ),
      );
    }
    return updates;
  }

  /// Refreshes all installed Snap packages via `pkexec snap refresh`.
  Future<int> updateAll() {
    return _shell.runStreaming(
      'snap',
      ['refresh'],
      usePkexec: true,
      label: 'Updating Snap applications',
    );
  }
}

final snapServiceProvider = Provider<SnapService>((ref) {
  return SnapService(ref.watch(shellServiceProvider.notifier));
});
