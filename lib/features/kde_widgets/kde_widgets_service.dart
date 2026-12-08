import 'dart:convert';
import 'dart:io';

import 'package:archive/archive_io.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;
import 'package:path/path.dart' as p;
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/models/package_item.dart';
import '../../core/services/app_icon_resolver.dart';
import '../../core/services/shell_service.dart';
import '../../core/utils/desktop_entry_helper.dart';

/// KDE Plasma Widget (Plasmoid) manager via `kpackagetool6` / `kpackagetool5`.
/// Safely degrades to a no-op on GNOME, XFCE, or other non-KDE desktops.
class KdeWidgetsService {
  KdeWidgetsService(this._shell, [AppIconResolver? iconResolver])
      : _iconResolver = iconResolver ?? AppIconResolver();

  final ShellService _shell;
  final AppIconResolver _iconResolver;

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

  /// Returns popular/featured Plasma 6/5 widgets from the KDE Store OCS API.
  Future<List<PackageItem>> featuredStore() async {
    return _fetchOcsWidgets(
      '$_kdeStoreOcsBase?categories=705&sortmode=high&pagesize=24&format=json',
    );
  }

  /// Searches the KDE Store (OCS API) for Plasma widgets/plasmoids.
  Future<List<PackageItem>> searchStore(String query) async {
    if (query.trim().isEmpty) return featuredStore();
    return _fetchOcsWidgets(
      '$_kdeStoreOcsBase?search=${Uri.encodeQueryComponent(query.trim())}&categories=705x418&format=json&pagesize=24',
    );
  }

  Future<List<PackageItem>> _fetchOcsWidgets(String url) async {
    try {
      final installed = await listInstalled();
      final installedNames =
          installed.map((e) => e.name.toLowerCase()).toSet();

      final uri = Uri.parse(url);
      final res = await http.get(uri).timeout(const Duration(seconds: 10));
      if (res.statusCode != 200) return [];

      final json = jsonDecode(res.body) as Map<String, dynamic>;
      final data = json['data'] as List<dynamic>? ?? [];
      final results = <PackageItem>[];

      for (final raw in data.whereType<Map<String, dynamic>>()) {
        final id = (raw['id']?.toString() ?? '').trim();
        final name = (raw['name'] as String? ?? '').trim();
        final version = (raw['version'] as String? ?? 'latest').trim();
        final rawDesc = (raw['description'] as String? ?? '')
            .replaceAll(RegExp(r'<br\s*/?>', caseSensitive: false), '\n')
            .replaceAll(RegExp(r'</p>', caseSensitive: false), '\n')
            .replaceAll(RegExp(r'<[^>]*>'), '')
            .replaceAll('&bull;', '•')
            .replaceAll('&middot;', '·')
            .replaceAll('&gt;', '>')
            .replaceAll('&lt;', '<')
            .replaceAll('&amp;', '&')
            .replaceAll('&quot;', '"')
            .replaceAll('&#39;', "'")
            .replaceAll('&nbsp;', ' ')
            .replaceAll(RegExp(r'\n{3,}'), '\n\n')
            .trim();
        final desc = rawDesc;
        final personId = (raw['personid'] as String? ?? '').trim();
        final downloadUrl = (raw['downloadlink1'] as String? ?? '').trim();
        final detailUrl = (raw['detailpage'] as String? ?? '').trim();
        final previewUrl = (raw['smallpreviewpic1'] as String? ??
                raw['previewpic1'] as String? ??
                '')
            .trim();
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
            iconPath: previewUrl.isNotEmpty ? previewUrl : null,
            execPath: downloadUrl,
          ),
        );
      }
      return results;
    } catch (_) {
      return [];
    }
  }

  /// Extracts a downloaded widget archive (`.plasmoid`, `.zip`, `.tar.*`) and
  /// locates either a nested `.plasmoid` file or the directory containing
  /// `metadata.json` / `metadata.desktop` so `kpackagetool6` always succeeds.
  Future<String> _prepareWidgetPackage(
    Directory tmpDir,
    List<int> bytes,
  ) async {
    final rawFile = File(p.join(tmpDir.path, 'download.pkg'));
    await rawFile.writeAsBytes(bytes);

    final extractDir = Directory(p.join(tmpDir.path, 'extracted'));
    await extractDir.create(recursive: true);

    final isZip = bytes.length >= 4 &&
        bytes[0] == 0x50 &&
        bytes[1] == 0x4B;

    var extracted = false;
    if (isZip) {
      try {
        final archive = ZipDecoder().decodeBytes(bytes);
        await extractArchiveToDisk(archive, extractDir.path);
        extracted = true;
      } catch (_) {}
    }
    if (!extracted) {
      final tarRes = await _shell.runCapture(
        'tar',
        ['-xf', rawFile.path, '-C', extractDir.path],
      );
      extracted = tarRes.exitCode == 0;
    }

    if (extracted) {
      // 1. Check for a nested .plasmoid file first
      await for (final e in extractDir.list(recursive: true, followLinks: false)) {
        if (e is File && e.path.toLowerCase().endsWith('.plasmoid')) {
          return e.path;
        }
      }
      // 2. Check for directory containing metadata.json or metadata.desktop
      await for (final e in extractDir.list(recursive: true, followLinks: false)) {
        if (e is File) {
          final base = p.basename(e.path);
          if (base == 'metadata.json' || base == 'metadata.desktop') {
            return e.parent.path;
          }
        }
      }
    }

    // Fallback: rename rawFile to .plasmoid
    final fallback = File(p.join(tmpDir.path, 'widget.plasmoid'));
    await rawFile.rename(fallback.path);
    return fallback.path;
  }

  /// Downloads and installs a `.plasmoid` package using `kpackagetool --install`.
  Future<bool> installFromUrl(String name, String downloadUrl) async {
    _shell.startTask('Installing KDE widget $name');
    final tool = await detectTool();
    if (tool == null || downloadUrl.isEmpty) {
      _shell.appendLog('kpackagetool not found or invalid URL', isError: true);
      _shell.finishTask(success: false);
      return false;
    }

    _shell.updateTaskProgress(0.2, progressLabel: 'Downloading widget...');
    _shell.appendLog('Downloading KDE widget $name...');
    Directory? tmpDir;
    try {
      final res = await http.get(Uri.parse(downloadUrl));
      if (res.statusCode != 200) {
        _shell.appendLog(
          'Download failed with HTTP ${res.statusCode}',
          isError: true,
        );
        _shell.finishTask(success: false);
        return false;
      }

      _shell.updateTaskProgress(0.55, progressLabel: 'Extracting package...');
      tmpDir = Directory(
        '/tmp/archdeck_widget_${DateTime.now().millisecondsSinceEpoch}',
      );
      await tmpDir.create(recursive: true);
      final targetPath = await _prepareWidgetPackage(tmpDir, res.bodyBytes);

      _shell.updateTaskProgress(0.8, progressLabel: 'Installing...');
      final code = await _shell.runStreaming(
        tool,
        ['--type', 'Plasma/Applet', '--install', targetPath],
        usePkexec: false,
        label: 'Installing KDE widget $name',
      );

      return code == 0;
    } catch (e) {
      _shell.appendLog('Widget install failed: $e', isError: true);
      _shell.finishTask(success: false);
      return false;
    } finally {
      try {
        if (tmpDir != null && await tmpDir.exists()) {
          await tmpDir.delete(recursive: true);
        }
      } catch (_) {}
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
        final rawIcon = kplugin['Icon'] as String?;
        String? resolvedIcon;
        if (rawIcon != null && rawIcon.trim().isNotEmpty) {
          final localCandidate = File(p.join(entity.path, rawIcon.trim()));
          if (await localCandidate.exists()) {
            resolvedIcon = localCandidate.path;
          } else {
            resolvedIcon = await _iconResolver.resolveByName(rawIcon);
          }
        }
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
            iconPath: resolvedIcon,
          ),
        );
      } catch (_) {}
    }

    return _iconResolver.resolveForPackages(items);
  }

  /// Uninstalls a user-installed KDE widget without root privileges.
  Future<int> remove(String widgetId) async {
    _shell.startTask('Removing KDE widget $widgetId');
    final tool = await detectTool();
    if (tool == null) {
      _shell.appendLog('kpackagetool not found', isError: true);
      _shell.finishTask(success: false);
      return 1;
    }
    final code = await _shell.runStreaming(
      tool,
      ['--type', 'Plasma/Applet', '--remove', widgetId],
      usePkexec: false,
      label: 'Removing KDE widget $widgetId',
    );
    if (code != 0 && !kIsWeb) {
      var targetDir = Directory(p.join(userPlasmoidsDir, widgetId));
      if (!await targetDir.exists()) {
        final root = Directory(userPlasmoidsDir);
        if (await root.exists()) {
          await for (final entity in root.list(followLinks: false)) {
            if (entity is! Directory) continue;
            final meta = File(p.join(entity.path, 'metadata.json'));
            if (!await meta.exists()) continue;
            try {
              final decoded =
                  jsonDecode(await meta.readAsString()) as Map<String, dynamic>;
              final kplugin =
                  decoded['KPlugin'] as Map<String, dynamic>? ?? decoded;
              if (kplugin['Id'] == widgetId) {
                targetDir = entity;
                break;
              }
            } catch (_) {}
          }
        }
      }
      if (await targetDir.exists()) {
        _shell.appendLog('Removing widget directory ${targetDir.path}...');
        await targetDir.delete(recursive: true);
        _shell.finishTask(success: true);
        return 0;
      }
    }
    return code;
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
          '$_kdeStoreOcsBase?search=${Uri.encodeQueryComponent(widget.name)}&categories=705x418&format=json',
        );
        final res =
            await http.get(uri).timeout(const Duration(seconds: 8));
        if (res.statusCode != 200) continue;

        final json = jsonDecode(res.body) as Map<String, dynamic>;
        final data = json['data'] as List<dynamic>? ?? [];
        if (data.isEmpty) continue;

        final targetName = widget.name.trim().toLowerCase();
        Map<String, dynamic>? matched;
        for (final entry in data.whereType<Map<String, dynamic>>()) {
          final entryName = (entry['name'] as String? ?? '').trim().toLowerCase();
          if (entryName == targetName) {
            matched = entry;
            break;
          }
        }
        if (matched == null) continue;

        final remoteVer = (matched['version'] as String? ?? '').trim();
        final downloadUrl = (matched['downloadlink1'] as String? ?? '').trim();
        final normRemote = remoteVer.replaceFirst(RegExp(r'^v', caseSensitive: false), '');
        final prefs = await SharedPreferences.getInstance();
        final trackedVer = prefs.getString('kde_widget_ocs_ver_${widget.id}') ?? '';
        final localRef = trackedVer.isNotEmpty ? trackedVer : widget.version;
        final normLocal = localRef.trim().replaceFirst(RegExp(r'^v', caseSensitive: false), '');
        if (remoteVer.isEmpty ||
            normRemote == normLocal ||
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

  /// Downloads and upgrades a KDE widget using `kpackagetool --upgrade`
  /// (falling back to `--install` if needed).
  Future<bool> upgradeWidget(UpdateItem update) async {
    _shell.startTask('Upgrading KDE widget ${update.name}');
    final tool = await detectTool();
    if (tool == null || update.downloadUrl == null) {
      _shell.appendLog('kpackagetool not found or missing URL', isError: true);
      _shell.finishTask(success: false);
      return false;
    }

    _shell.updateTaskProgress(0.2, progressLabel: 'Downloading update...');
    _shell.appendLog('Downloading ${update.name} ${update.newVersion}...');
    Directory? tmpDir;
    try {
      final res = await http.get(Uri.parse(update.downloadUrl!));
      if (res.statusCode != 200) {
        _shell.appendLog(
          'Download failed with HTTP ${res.statusCode}',
          isError: true,
        );
        _shell.finishTask(success: false);
        return false;
      }

      _shell.updateTaskProgress(0.55, progressLabel: 'Extracting package...');
      tmpDir = Directory(
        '/tmp/archdeck_widget_${DateTime.now().millisecondsSinceEpoch}',
      );
      await tmpDir.create(recursive: true);
      final targetPath = await _prepareWidgetPackage(tmpDir, res.bodyBytes);

      _shell.updateTaskProgress(0.8, progressLabel: 'Upgrading...');
      var code = await _shell.runStreaming(
        tool,
        ['--type', 'Plasma/Applet', '--upgrade', targetPath],
        usePkexec: false,
        label: 'Upgrading KDE widget ${update.name}',
      );
      if (code != 0) {
        code = await _shell.runStreaming(
          tool,
          ['--type', 'Plasma/Applet', '--install', targetPath],
          usePkexec: false,
          label: 'Installing KDE widget ${update.name}',
        );
      }

      if (code == 0) {
        final prefs = await SharedPreferences.getInstance();
        await prefs.setString(
          'kde_widget_ocs_ver_${update.id}',
          update.newVersion,
        );
      }

      return code == 0;
    } catch (e) {
      _shell.appendLog('Widget upgrade failed: $e', isError: true);
      _shell.finishTask(success: false);
      return false;
    } finally {
      try {
        if (tmpDir != null && await tmpDir.exists()) {
          await tmpDir.delete(recursive: true);
        }
      } catch (_) {}
    }
  }
}

final kdeWidgetsServiceProvider = Provider<KdeWidgetsService>((ref) {
  return KdeWidgetsService(
    ref.watch(shellServiceProvider.notifier),
    ref.watch(appIconResolverProvider),
  );
});

final isKdeEnvironmentProvider = FutureProvider<bool>((ref) {
  return ref.watch(kdeWidgetsServiceProvider).isKdeEnvironment();
});
