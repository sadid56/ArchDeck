import 'dart:convert';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;
import 'package:path/path.dart' as p;

import '../../core/models/package_item.dart';
import '../../core/services/local_app_store.dart';
import '../../core/services/shell_service.dart';
import '../../core/utils/desktop_entry_helper.dart';

class AppImageInspection {
  const AppImageInspection({
    required this.sourcePath,
    required this.tempDir,
    required this.appName,
    required this.comment,
    required this.categories,
    this.extractedIconPath,
  });

  final String sourcePath;
  final String tempDir;
  final String appName;
  final String comment;
  final String categories;
  final String? extractedIconPath;
}

class AppImageService {
  AppImageService(this._shell, this._store);

  final ShellService _shell;
  final LocalAppStore _store;

  /// Extracts `.desktop`, `.DirIcon`, and hicolor icons from an AppImage into
  /// `/tmp` and returns parsed metadata + best icon path.
  Future<AppImageInspection> inspect(String filePath) async {
    final tempDir =
        '/tmp/archdeck_appimage_${DateTime.now().millisecondsSinceEpoch}';
    await Directory(tempDir).create(recursive: true);

    await Process.run('chmod', ['+x', filePath]);

    // Extract .desktop, .DirIcon, and hicolor icons into tempDir
    await _shell.runCapture(
      filePath,
      ['--appimage-extract', '*.desktop'],
      workingDirectory: tempDir,
    );
    await _shell.runCapture(
      filePath,
      ['--appimage-extract', '.DirIcon'],
      workingDirectory: tempDir,
    );
    await _shell.runCapture(
      filePath,
      ['--appimage-extract', 'usr/share/icons/hicolor'],
      workingDirectory: tempDir,
    );

    final squashRoot = p.join(tempDir, 'squashfs-root');
    String appName = p.basenameWithoutExtension(filePath);
    String comment = '';
    String categories = 'Utility;';
    String? iconName;

    // Parse first .desktop file found in squashfs-root
    final rootDir = Directory(squashRoot);
    if (await rootDir.exists()) {
      await for (final entity
          in rootDir.list(recursive: true, followLinks: false)) {
        if (entity is File && entity.path.endsWith('.desktop')) {
          final parsed =
              DesktopEntryHelper.parseDesktopFile(await entity.readAsString());
          if (parsed.name != null && parsed.name!.isNotEmpty) {
            appName = parsed.name!;
          }
          if (parsed.comment != null && parsed.comment!.isNotEmpty) {
            comment = parsed.comment!;
          }
          if (parsed.categories != null && parsed.categories!.isNotEmpty) {
            categories = parsed.categories!;
          }
          iconName = parsed.icon;
          break;
        }
      }
    }

    // Locate highest-resolution .svg or .png icon
    final bestIcon = await _findBestIcon(filePath, squashRoot, iconName);

    return AppImageInspection(
      sourcePath: filePath,
      tempDir: tempDir,
      appName: appName,
      comment: comment,
      categories: categories,
      extractedIconPath: bestIcon,
    );
  }

  Future<String?> _findBestIcon(
    String filePath,
    String squashRoot,
    String? iconName,
  ) async {
    final hicolorDir = Directory(p.join(squashRoot, 'usr', 'share', 'icons', 'hicolor'));
    final candidates = <File>[];

    if (await hicolorDir.exists()) {
      await for (final entity
          in hicolorDir.list(recursive: true, followLinks: true)) {
        if (entity is File) {
          final lower = entity.path.toLowerCase();
          if (lower.endsWith('.svg') || lower.endsWith('.png')) {
            if (iconName == null ||
                iconName.isEmpty ||
                p.basenameWithoutExtension(entity.path) == iconName) {
              candidates.add(entity);
            }
          }
        }
      }
    }

    if (candidates.isNotEmpty) {
      candidates.sort((a, b) => _scoreIcon(b.path).compareTo(_scoreIcon(a.path)));
      return candidates.first.path;
    }

    // Extract root-level icon matching desktop Icon= if hicolor had no match
    if (iconName != null && iconName.isNotEmpty) {
      await _shell.runCapture(
        filePath,
        ['--appimage-extract', '$iconName.*'],
        workingDirectory: squashRoot.endsWith('squashfs-root')
            ? p.dirname(squashRoot)
            : squashRoot,
      );
      for (final ext in ['.svg', '.png']) {
        final f = File(p.join(squashRoot, '$iconName$ext'));
        if (await f.exists()) return f.path;
      }
    }

    // Fallback to .DirIcon (resolve symlink & extract target if needed)
    final dirIconPath = p.join(squashRoot, '.DirIcon');
    final linkType = FileSystemEntity.typeSync(dirIconPath, followLinks: false);
    if (linkType == FileSystemEntityType.link) {
      final target = await Link(dirIconPath).target();
      final cleanTarget = target.replaceFirst(RegExp(r'^\./'), '');
      final resolved = p.isAbsolute(target)
          ? target
          : p.normalize(p.join(squashRoot, cleanTarget));
      if (!await File(resolved).exists() && !p.isAbsolute(target)) {
        await _shell.runCapture(
          filePath,
          ['--appimage-extract', cleanTarget],
          workingDirectory: p.dirname(squashRoot),
        );
      }
      if (await File(resolved).exists()) return resolved;
    } else if (await File(dirIconPath).exists()) {
      return dirIconPath;
    }

    // Final fallback: any .svg or .png directly in squashfs-root
    final rootDir = Directory(squashRoot);
    if (await rootDir.exists()) {
      await for (final entity in rootDir.list(followLinks: true)) {
        if (entity is File) {
          final lower = entity.path.toLowerCase();
          if (lower.endsWith('.svg') || lower.endsWith('.png')) {
            return entity.path;
          }
        }
      }
    }

    return null;
  }

  int _scoreIcon(String path) {
    final lower = path.toLowerCase();
    if (lower.endsWith('.svg')) return 10000;
    final resMatch = RegExp(r'(\d+)x\1').firstMatch(lower);
    if (resMatch != null) {
      return int.tryParse(resMatch.group(1)!) ?? 64;
    }
    if (lower.contains('scalable')) return 10000;
    return 32;
  }

  /// Integrates an AppImage into [appImageDir], installs its icon, creates a
  /// `.desktop` entry, and registers it in [LocalAppStore].
  Future<LocalAppRecord> install({
    required AppImageInspection inspection,
    required String appName,
    required String appImageDir,
    String comment = '',
    String categories = 'Utility;',
    String? githubRepo,
    String version = 'local',
  }) async {
    _shell.startTask('Installing $appName (AppImage)');
    try {
      final slug = DesktopEntryHelper.slugify(appName);
      final destDir = Directory(appImageDir);
      if (!await destDir.exists()) {
        await destDir.create(recursive: true);
      }

      final srcFile = File(inspection.sourcePath);
      final sizeMb =
          ((await srcFile.length()) / (1024 * 1024)).toStringAsFixed(1);
      final destAppImage = p.join(appImageDir, '$slug.AppImage');
      _shell.updateTaskProgress(0.2, progressLabel: '$sizeMb MiB');
      _shell.appendLog('Copying AppImage ($sizeMb MiB) to $destAppImage...');
      await srcFile.copy(destAppImage);
      await Process.run('chmod', ['+x', destAppImage]);

      _shell.updateTaskProgress(0.6, progressLabel: '$sizeMb MiB');

      // Copy icon to ~/.local/share/icons/
      String? installedIconPath;
      if (inspection.extractedIconPath != null &&
          await File(inspection.extractedIconPath!).exists()) {
        final iconsDir = Directory(DesktopEntryHelper.iconsDir);
        if (!await iconsDir.exists()) {
          await iconsDir.create(recursive: true);
        }
        var ext = p.extension(inspection.extractedIconPath!).toLowerCase();
        if (ext.isEmpty) ext = '.png';
        installedIconPath = p.join(DesktopEntryHelper.iconsDir, '$slug$ext');
        await File(inspection.extractedIconPath!).copy(installedIconPath);
        _shell.appendLog('Installed icon to $installedIconPath');
      }

      final hasFuse2 = await File('/usr/lib/libfuse.so.2').exists() ||
          await File('/usr/lib64/libfuse.so.2').exists() ||
          await File('/lib/x86_64-linux-gnu/libfuse.so.2').exists();

      _shell.updateTaskProgress(0.8, progressLabel: '$sizeMb MiB');
      final desktopPath = await DesktopEntryHelper.createDesktopEntry(
        appName: appName,
        execPath: destAppImage,
        iconPath: installedIconPath,
        comment: comment,
        categories: categories,
        customSlug: 'archdeck-$slug',
        execPrefix: hasFuse2 ? null : 'env APPIMAGE_EXTRACT_AND_RUN=1',
      );
      if (!hasFuse2) {
        _shell.appendLog(
          'libfuse.so.2 not found — enabled APPIMAGE_EXTRACT_AND_RUN=1 in desktop entry',
        );
      }
      _shell.appendLog('Created desktop entry: $desktopPath');

      // Cleanup temp directory
      try {
        final temp = Directory(inspection.tempDir);
        if (await temp.exists()) await temp.delete(recursive: true);
      } catch (_) {}

      final record = LocalAppRecord(
        id: 'appimage:$slug',
        name: appName,
        source: PackageSource.appImage,
        version: version,
        installPath: destAppImage,
        execPath: destAppImage,
        installedAt: DateTime.now(),
        description: comment,
        iconPath: installedIconPath,
        desktopFilePath: desktopPath,
        githubRepo: githubRepo?.trim().isNotEmpty == true
            ? _normalizeGithubRepo(githubRepo!.trim())
            : null,
      );

      await _store.upsert(record);
      _shell.appendLog('✓ $appName integrated successfully!', isCommand: true);
      _shell.finishTask(success: true);
      return record;
    } catch (e) {
      _shell.appendLog('✗ AppImage installation failed: $e', isError: true);
      _shell.finishTask(success: false);
      rethrow;
    }
  }

  String _normalizeGithubRepo(String input) {
    final cleaned = input
        .replaceFirst(RegExp(r'^https?://github\.com/'), '')
        .replaceAll(RegExp(r'^/+|/+$'), '');
    final parts = cleaned.split('/');
    if (parts.length >= 2) {
      return '${parts[0]}/${parts[1]}';
    }
    return cleaned;
  }

  /// Checks GitHub Releases API for updates on AppImages that have [githubRepo] set.
  Future<List<UpdateItem>> checkUpdates() async {
    final all = await _store.loadAll();
    final appImages = all
        .where((e) =>
            e.source == PackageSource.appImage &&
            e.githubRepo != null &&
            e.githubRepo!.contains('/'))
        .toList();

    final updates = <UpdateItem>[];
    for (final app in appImages) {
      try {
        final uri = Uri.parse(
          'https://api.github.com/repos/${app.githubRepo}/releases/latest',
        );
        final res = await http.get(
          uri,
          headers: {'Accept': 'application/vnd.github+json'},
        ).timeout(const Duration(seconds: 10));
        if (res.statusCode != 200) continue;

        final json = jsonDecode(res.body) as Map<String, dynamic>;
        final tagName = (json['tag_name'] as String? ?? '').trim();
        if (tagName.isEmpty || tagName == app.version) continue;

        final assets = json['assets'] as List<dynamic>? ?? [];
        String? downloadUrl;
        for (final asset in assets.whereType<Map<String, dynamic>>()) {
          final name = (asset['name'] as String? ?? '').toLowerCase();
          if (name.endsWith('.appimage') &&
              (name.contains('x86_64') ||
                  name.contains('amd64') ||
                  !name.contains('arm'))) {
            downloadUrl = asset['browser_download_url'] as String?;
            break;
          }
        }

        if (downloadUrl != null) {
          updates.add(
            UpdateItem(
              id: app.id,
              name: app.name,
              currentVersion: app.version,
              newVersion: tagName,
              source: PackageSource.appImage,
              repository: app.githubRepo,
              downloadUrl: downloadUrl,
            ),
          );
        }
      } catch (_) {}
    }
    return updates;
  }

  /// Downloads and replaces an existing AppImage from a GitHub release URL.
  Future<bool> updateFromGitHub(
    UpdateItem update,
  ) async {
    if (update.downloadUrl == null) return false;
    final all = await _store.loadAll();
    final record = all.where((e) => e.id == update.id).firstOrNull;
    if (record == null) return false;

    _shell.appendLog(
      'Downloading ${update.name} ${update.newVersion} from GitHub...',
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

      final tmpFile = File('${record.installPath}.tmp');
      await tmpFile.writeAsBytes(res.bodyBytes);
      await Process.run('chmod', ['+x', tmpFile.path]);
      await tmpFile.rename(record.installPath);

      final updated = LocalAppRecord(
        id: record.id,
        name: record.name,
        source: record.source,
        version: update.newVersion,
        installPath: record.installPath,
        execPath: record.execPath,
        installedAt: DateTime.now(),
        description: record.description,
        iconPath: record.iconPath,
        desktopFilePath: record.desktopFilePath,
        githubRepo: record.githubRepo,
      );
      await _store.upsert(updated);
      _shell.appendLog('✓ Updated ${record.name} to ${update.newVersion}',
          isCommand: true);
      return true;
    } catch (e) {
      _shell.appendLog('Update failed: $e', isError: true);
      return false;
    }
  }
}

final appImageServiceProvider = Provider<AppImageService>((ref) {
  return AppImageService(
    ref.watch(shellServiceProvider.notifier),
    ref.watch(localAppStoreProvider),
  );
});
