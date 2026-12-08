import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/models/package_item.dart';
import '../../core/services/shell_service.dart';

/// Linux Vendor Firmware Service (LVFS) integration via `fwupdmgr`.
/// Works across all Linux desktop environments (KDE Plasma, GNOME, Hyprland, etc.).
class FirmwareService {
  FirmwareService(this._shell);

  final ShellService _shell;

  Future<bool> isAvailable() => _shell.commandExists('fwupdmgr');

  /// Checks for pending firmware updates using `fwupdmgr get-updates --json`.
  Future<List<UpdateItem>> checkUpdates() async {
    if (!await isAvailable()) return [];

    // Silently refresh metadata if possible; ignore non-zero (offline/rate-limit)
    await _shell.runCapture('fwupdmgr', ['refresh', '--force']);

    final res = await _shell.runCapture('fwupdmgr', ['get-updates', '--json']);
    final stdout = (res.stdout as String).trim();
    // fwupdmgr returns exitCode 2 when no updates are available
    if (stdout.isEmpty) return [];

    try {
      final decoded = jsonDecode(stdout) as Map<String, dynamic>;
      final devices = decoded['Devices'] as List<dynamic>? ?? [];
      final updates = <UpdateItem>[];

      for (final dev in devices.whereType<Map<String, dynamic>>()) {
        final devName = dev['Name'] as String? ?? 'Firmware Device';
        final devId = dev['DeviceId'] as String? ?? devName;
        final currentVer = dev['Version'] as String? ?? 'installed';
        final releases = dev['Releases'] as List<dynamic>? ?? [];
        if (releases.isEmpty) continue;

        final latest = releases.first;
        if (latest is! Map<String, dynamic>) continue;
        final newVer = latest['Version'] as String? ?? '';
        if (newVer.isEmpty || newVer == currentVer) continue;

        updates.add(
          UpdateItem(
            id: 'firmware:$devId',
            name: devName,
            currentVersion: currentVer,
            newVersion: newVer,
            source: PackageSource.firmware,
            repository: 'LVFS',
          ),
        );
      }

      return updates;
    } catch (_) {
      return [];
    }
  }

  /// Applies all available firmware updates via `pkexec fwupdmgr update -y`.
  Future<int> updateAll() {
    return _shell.runStreaming(
      'fwupdmgr',
      ['update', '-y'],
      usePkexec: true,
      label: 'Updating system firmware (fwupdmgr)',
    );
  }
}

final firmwareServiceProvider = Provider<FirmwareService>((ref) {
  return FirmwareService(ref.watch(shellServiceProvider.notifier));
});
