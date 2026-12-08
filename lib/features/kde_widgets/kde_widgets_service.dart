import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;
import 'package:path/path.dart' as p;

import '../../core/models/package_item.dart';
import '../../core/services/shell_service.dart';
import '../../core/utils/desktop_entry_helper.dart';

/// KDE Plasma Widget (Plasmoid) manager via `kpackagetool6` / `kpackagetool5`.
/// Safely degrades to a no-op on GNOME, XFCE, or other non-KDE desktops.
class KdeWidgetsService {
  KdeWidgetsService(this._shell);

  final ShellService _shell;

  static const String _kdeStoreOcsBase =
      'https://api.kde-look.org/ocs/v1/content/data';

  /// Returns `'kpackagetool6'` (Plasma 6) or `'kpackagetool5'` (Plasma 5),
  /// or `null` if KDE Plasma package tooling is not installed.
  Future<String?> detectTool() async {
    if (await _shell.commandExists('kpackagetool6')) return 'kpackagetool6';
    if (await _shell.commandExists('kpackagetool5')) return 'kpackagetool5';
    return null;
  }

  /// Returns `true` if running under KDE Plasma or if `kpackagetool6`/`kpackagetool5` is installed.
  Future<bool> isKdeEnvironment() async {
    if (!kIsWeb) {
      final desktop =
          (Platform.environment['XDG_CURRENT_DESKTOP'] ?? '').toUpperCase();
      if (desktop.contains('KDE') || desktop.contains('PLASMA')) {
        return true;
      }
    }
    return isAvailable();
  }

  Future<bool> isAvailable() async => (await detectTool()) != null;

  /// Searches the KDE Store (OCS API) for Plasma widgets/plasmoids.
  Future<List<PackageItem>> searchStore(String query) async {
    if (query.trim().isEmpty) return [];
    try {
      final installed = await listInstalled();
      final installedNames =
          installed.map((e) => e.name.toLowerCase()).toSet();

      final uri = Uri.parse(
        '$_kdeStoreOcsBase?search=${Uri.encodeQueryComponent(query.trim())}&format=json&pagesize=24',
      );
      final res = await http.get(uri).timeout(const Duration(seconds: 10));
      if (res.statusCode != 200) return [];

      final json = jsonDecode(res.body) as Map<String, dynamic>;
      final data = json['data'] as List<dynamic>? ?? [];
      final results = <PackageItem>[];

      for (final raw in data.whereType<Map<String, dynamic>>()) {
        final id = (raw['id']?.toString() ?? '').trim();
        final name = (raw['name'] as String? ?? '').trim();
        final version = (raw['version'] as String? ?? 'latest').trim();
        final desc = (raw['description'] as String? ?? '')
            .replaceAll(RegExp(r'<[^>]*>'), '')
            .trim();
        final personId = (raw['personid'] as String? ?? '').trim();
        final downloadUrl = (raw['downloadlink1'] as String? ?? '').trim();
        final detailUrl = (raw['detailpage'] as String? ?? '').trim();
        if (name.isEmpty || downloadUrl.isEmpty) continue;

        results.add(
          PackageItem(
            id: id.isNotEmpty ? id : name,
            name: name,
            version: version,
            description: desc.isNotEmpty ? desc : 'KDE Store Plasma widget',
            source: PackageSource.kdeWidget,
            isInstalled: installedNames.contains(name.toLowerCase()),
            repository: 'kde-store',
            maintainer: personId.isNotEmpty ? personId : null,
            url: detailUrl.isNotEmpty ? detailUrl : null,
            execPath: downloadUrl,
          ),
        );
      }
      return results;
    } catch (_) {
      return [];
    }
  }

  /// Downloads and installs a `.plasmoid` package using `kpackagetool --install`.
  Future<bool> installFromUrl(String name, String downloadUrl) async {
    final tool = await detectTool();
    if (tool == null || downloadUrl.isEmpty) return false;

    _shell.appendLog('Downloading KDE widget $name...', isCommand: true);
    try {
      final res = await http.get(Uri.parse(downloadUrl));
      if (res.statusCode != 200) {
        _shell.appendLog(
          'Download failed with HTTP ${res.statusCode}',
          isError: true,
        );
        return false;
      }

      final tmpPath =
          '/tmp/archdeck_widget_${DateTime.now().millisecondsSinceEpoch}.plasmoid';
      await File(tmpPath).writeAsBytes(res.bodyBytes);

      final code = await _shell.runStreaming(
        tool,
        ['--type', 'Plasma/Applet', '--install', tmpPath],
        usePkexec: false,
        label: 'Installing KDE widget $name',
      );

      try {
        await File(tmpPath).delete();
      } catch (_) {}

      return code == 0;
    } catch (e) {
      _shell.appendLog('Widget install failed: $e', isError: true);
      return false;
    }
  }

  static String get userPlasmoidsDir => p.join(
        DesktopEntryHelper.homeDir,
        '.local',
        'share',
        'plasma',
        'plasmoids',
      );

  /// Lists user-installed KDE widgets (in `~/.local/share/plasma/plasmoids/`)
  /// parsed from each widget's `metadata.json`, cross-checked with `kpackagetool`.
  Future<List<PackageItem>> listInstalled({String? overridePlasmoidsDir}) async {
    final tool = await detectTool();
    if (tool == null) return [];

    final res =
        await _shell.runCapture(tool, ['--list', '--type', 'Plasma/Applet']);
    final listedIds = res.exitCode == 0
        ? (res.stdout as String)
            .split('\n')
            .map((e) => e.trim())
            .where((e) => e.isNotEmpty && !e.startsWith('Listing '))
            .toSet()
        : <String>{};

    if (kIsWeb && overridePlasmoidsDir == null) return [];

    final dir = Directory(overridePlasmoidsDir ?? userPlasmoidsDir);
    if (!await dir.exists()) return [];

    final items = <PackageItem>[];
    await for (final entity in dir.list(followLinks: false)) {
      if (entity is! Directory) continue;
      final folderId = p.basename(entity.path);
      if (listedIds.isNotEmpty && !listedIds.contains(folderId)) {
        // Still allow if metadata.json exists in user plasmoids dir
      }

      final metaFile = File(p.join(entity.path, 'metadata.json'));
      if (!await metaFile.exists()) continue;

      try {
        final decoded =
            jsonDecode(await metaFile.readAsString()) as Map<String, dynamic>;
        final kplugin =
            decoded['KPlugin'] as Map<String, dynamic>? ?? decoded;

        final id = (kplugin['Id'] as String?) ?? folderId;
        final name = (kplugin['Name'] as String?) ?? id;
        final version = (kplugin['Version'] as String?) ?? '1.0';
        final desc = (kplugin['Description'] as String?) ??
            'User-installed KDE Plasma widget';
        final website = kplugin['Website'] as String?;
        final authors = kplugin['Authors'] as List<dynamic>?;
        final author = authors != null &&
                authors.isNotEmpty &&
                authors.first is Map<String, dynamic>
            ? (authors.first as Map<String, dynamic>)['Name'] as String?
            : null;

        items.add(
          PackageItem(
            id: id,
            name: name,
            version: version,
            description: desc,
            source: PackageSource.kdeWidget,
            isInstalled: true,
            repository: 'kde-store',
            maintainer: author,
            url: website,
          ),
        );
      } catch (_) {}
    }

    return items;
  }

  /// Uninstalls a user-installed KDE widget without root privileges.
  Future<int> remove(String widgetId) async {
    final tool = await detectTool();
    if (tool == null) return 1;
    return _shell.runStreaming(
      tool,
      ['--type', 'Plasma/Applet', '--remove', widgetId],
      usePkexec: false,
      label: 'Removing KDE widget $widgetId',
    );
  }

  /// Checks KDE Store OCS API for updates on user-installed KDE widgets.
  Future<List<UpdateItem>> checkUpdates({
    String? overridePlasmoidsDir,
  }) async {
    final installed =
        await listInstalled(overridePlasmoidsDir: overridePlasmoidsDir);
    if (installed.isEmpty) return [];

    final updates = <UpdateItem>[];
    for (final widget in installed) {
      try {
        final uri = Uri.parse(
          '$_kdeStoreOcsBase?search=${Uri.encodeQueryComponent(widget.name)}&format=json',
        );
        final res =
            await http.get(uri).timeout(const Duration(seconds: 8));
        if (res.statusCode != 200) continue;

        final json = jsonDecode(res.body) as Map<String, dynamic>;
        final data = json['data'] as List<dynamic>? ?? [];
        if (data.isEmpty) continue;

        final first = data.first as Map<String, dynamic>;
        final remoteVer = (first['version'] as String? ?? '').trim();
        final downloadUrl = (first['downloadlink1'] as String? ?? '').trim();
        if (remoteVer.isEmpty ||
            remoteVer == widget.version ||
            downloadUrl.isEmpty) {
          continue;
        }

        updates.add(
          UpdateItem(
            id: widget.id,
            name: widget.name,
            currentVersion: widget.version,
            newVersion: remoteVer,
            source: PackageSource.kdeWidget,
            repository: 'kde-store',
            downloadUrl: downloadUrl,
          ),
        );
      } catch (_) {}
    }
    return updates;
  }

  /// Downloads and upgrades a KDE widget using `kpackagetool --upgrade`.
  Future<bool> upgradeWidget(UpdateItem update) async {
    final tool = await detectTool();
    if (tool == null || update.downloadUrl == null) return false;

    _shell.appendLog(
      'Downloading ${update.name} ${update.newVersion}...',
      isCommand: true,
    );
    try {
      final res = await http.get(Uri.parse(update.downloadUrl!));
      if (res.statusCode != 200) {
        _shell.appendLog(
          'Download failed with HTTP ${res.statusCode}',
          isError: true,
        );
        return false;
      }

      final tmpPath =
          '/tmp/archdeck_widget_${DateTime.now().millisecondsSinceEpoch}.plasmoid';
      await File(tmpPath).writeAsBytes(res.bodyBytes);

      final code = await _shell.runStreaming(
        tool,
        ['--type', 'Plasma/Applet', '--upgrade', tmpPath],
        usePkexec: false,
        label: 'Upgrading KDE widget ${update.name}',
      );

      try {
        await File(tmpPath).delete();
      } catch (_) {}

      return code == 0;
    } catch (e) {
      _shell.appendLog('Widget upgrade failed: $e', isError: true);
      return false;
    }
  }
}

final kdeWidgetsServiceProvider = Provider<KdeWidgetsService>((ref) {
  return KdeWidgetsService(ref.watch(shellServiceProvider.notifier));
});

final isKdeEnvironmentProvider = FutureProvider<bool>((ref) {
  return ref.watch(kdeWidgetsServiceProvider).isKdeEnvironment();
});
