import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive_io.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;
import 'package:path/path.dart' as p;

import '../../core/models/package_item.dart';
import '../../core/services/local_app_store.dart';
import '../../core/services/shell_service.dart';
import '../../core/utils/desktop_entry_helper.dart';

class TarballInspection {
  const TarballInspection({
    required this.sourcePath,
    required this.tempDir,
    required this.extractedRoot,
    required this.appName,
    required this.comment,
    required this.categories,
    this.detectedExecutable,
    this.detectedIcon,
  });

  final String sourcePath;
  final String tempDir;
  final String extractedRoot;
  final String appName;
  final String comment;
  final String categories;
  final String? detectedExecutable;
  final String? detectedIcon;
}

class TarballService {
  TarballService(this._shell, this._store);

  final ShellService _shell;
  final LocalAppStore _store;

  static bool isSupportedArchive(String filePath) {
    final lower = filePath.toLowerCase();
    return lower.endsWith('.tar.gz') ||
        lower.endsWith('.tgz') ||
        lower.endsWith('.tar.xz') ||
        lower.endsWith('.txz') ||
        lower.endsWith('.tar.zst') ||
        lower.endsWith('.tzst') ||
        lower.endsWith('.tar.bz2') ||
        lower.endsWith('.tbz2') ||
        lower.endsWith('.tar');
  }

  /// Extracts tarball to `/tmp` and runs smart heuristics to detect the main
  /// executable binary and highest-resolution square PNG or SVG icon.
  Future<TarballInspection> inspect(String filePath) async {
    final tempDir =
        '/tmp/archdeck_tarball_${DateTime.now().millisecondsSinceEpoch}';
    await Directory(tempDir).create(recursive: true);

    // Prefer native `tar` (handles .tar.zst, .tar.xz, .tar.gz natively on Arch)
    final tarRes = await _shell.runCapture('tar', ['-xf', filePath, '-C', tempDir]);
    if (tarRes.exitCode != 0) {
      // Fallback to Dart `archive` package for .tar.gz / .tar.bz2 / .tar
      await _extractWithDartArchive(filePath, tempDir);
    }

    // If archive unpacked into a single top-level directory, use that as root
    String extractedRoot = tempDir;
    final topEntries = await Directory(tempDir).list().toList();
    if (topEntries.length == 1 && topEntries.first is Directory) {
      extractedRoot = topEntries.first.path;
    }

    var appName = _cleanArchiveName(filePath);
    var comment = '';
    var categories = 'Utility;';
    String? desktopExec;
    String? desktopIconName;

    // Check if tarball ships a .desktop file
    await for (final entity
        in Directory(extractedRoot).list(recursive: true, followLinks: false)) {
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
        desktopExec = parsed.exec?.split(' ').first;
        desktopIconName = parsed.icon;
        break;
      }
    }

    final detectedExec =
        await _detectMainExecutable(extractedRoot, appName, desktopExec);
    final detectedIcon =
        await _detectBestIcon(extractedRoot, appName, desktopIconName);

    return TarballInspection(
      sourcePath: filePath,
      tempDir: tempDir,
      extractedRoot: extractedRoot,
      appName: appName,
      comment: comment,
      categories: categories,
      detectedExecutable: detectedExec,
      detectedIcon: detectedIcon,
    );
  }

  Future<void> _extractWithDartArchive(String filePath, String destDir) async {
    final lower = filePath.toLowerCase();
    final bytes = await File(filePath).readAsBytes();
    List<int> tarBytes = bytes;
    if (lower.endsWith('.tar.gz') || lower.endsWith('.tgz')) {
      tarBytes = GZipDecoder().decodeBytes(bytes);
    } else if (lower.endsWith('.tar.bz2') || lower.endsWith('.tbz2')) {
      tarBytes = BZip2Decoder().decodeBytes(bytes);
    }
    final archive = TarDecoder().decodeBytes(tarBytes);
    await extractArchiveToDisk(archive, destDir);
  }

  String _cleanArchiveName(String filePath) {
    var name = p.basename(filePath);
    for (final ext in [
      '.tar.gz',
      '.tar.xz',
      '.tar.zst',
      '.tar.bz2',
      '.tgz',
      '.txz',
      '.tzst',
      '.tbz2',
      '.tar',
    ]) {
      if (name.toLowerCase().endsWith(ext)) {
        name = name.substring(0, name.length - ext.length);
        break;
      }
    }
    // Strip trailing version/arch suffixes like -1.2.3-x86_64
    name = name.replaceFirst(
      RegExp(r'[-_](?:v?\d+\.\d+.*|x86_64|amd64|linux).*$',
          caseSensitive: false),
      '',
    );
    return name.isEmpty ? 'Application' : name;
  }

  Future<String?> _detectMainExecutable(
    String rootDir,
    String appName,
    String? desktopExec,
  ) async {
    final slug = DesktopEntryHelper.slugify(appName);
    final candidates = <_ScoredFile>[];

    await for (final entity
        in Directory(rootDir).list(recursive: true, followLinks: false)) {
      if (entity is! File) continue;
      final rel = p.relative(entity.path, from: rootDir);
      final base = p.basename(entity.path).toLowerCase();

      // Skip shared libraries, docs, images, archives
      if (base.contains('.so') ||
          base.endsWith('.png') ||
          base.endsWith('.svg') ||
          base.endsWith('.jpg') ||
          base.endsWith('.txt') ||
          base.endsWith('.md') ||
          base.endsWith('.json') ||
          base.endsWith('.desktop') ||
          base.endsWith('.pak') ||
          base.endsWith('.dat')) {
        continue;
      }

      final stat = await entity.stat();
      final isExecBit = (stat.mode & 0x49) != 0; // any +x bit
      final isElf = await _isElfBinary(entity);
      if (!isExecBit && !isElf) continue;

      int score = 0;
      if (isElf) score += 40;
      if (isExecBit) score += 20;
      if (rel.startsWith('bin/') || rel.contains('/bin/')) score += 35;
      if (!rel.contains('/')) score += 25; // top-level binary
      if (base == slug || base.contains(slug)) score += 60;
      if (desktopExec != null &&
          base == p.basename(desktopExec).toLowerCase()) {
        score += 100;
      }
      // Deprioritize helper/crashpad binaries
      if (base.contains('crashpad') ||
          base.contains('helper') ||
          base.contains('xdg-')) {
        score -= 50;
      }

      candidates.add(_ScoredFile(entity.path, score));
    }

    if (candidates.isEmpty) return null;
    candidates.sort((a, b) => b.score.compareTo(a.score));
    return candidates.first.path;
  }

  Future<bool> _isElfBinary(File file) async {
    try {
      final raf = await file.open();
      final header = await raf.read(4);
      await raf.close();
      return header.length == 4 &&
          header[0] == 0x7F &&
          header[1] == 0x45 &&
          header[2] == 0x4C &&
          header[3] == 0x46;
    } catch (_) {
      return false;
    }
  }

  /// Smart icon heuristic detector: prioritizes `/icons/` or `/pixmaps/`,
  /// avoids internal extension/theme sub-icons, matches app name tokens,
  /// and prefers `.svg` or highest-resolution square `.png`.
  Future<String?> _detectBestIcon(
    String rootDir,
    String appName,
    String? desktopIconName,
  ) async {
    final slug = DesktopEntryHelper.slugify(appName);
    final tokens = slug.split('-').where((t) => t.length >= 3).toList();
    final primaryToken = tokens.isNotEmpty ? tokens.first : slug;
    final candidates = <_ScoredFile>[];

    await for (final entity
        in Directory(rootDir).list(recursive: true, followLinks: true)) {
      if (entity is! File) continue;
      final rel = p.relative(entity.path, from: rootDir);
      final lower = rel.toLowerCase();
      if (!lower.endsWith('.svg') && !lower.endsWith('.png')) continue;

      int score = 0;
      final base = p.basenameWithoutExtension(lower);
      final depth = p.split(rel).length;

      // Strongly penalize internal extension, theme, and UI-widget icons
      if (lower.contains('/extensions/') ||
          lower.contains('/node_modules/') ||
          lower.contains('/themes/') ||
          lower.contains('/contrib/') ||
          lower.contains('/files/') ||
          lower.contains('ambient-glow')) {
        score -= 220;
      }

      if (lower.contains('usr/share/icons/') ||
          lower.contains('/pixmaps/') ||
          lower.contains('hicolor')) {
        score += 110;
      } else if (lower.contains('/icons/')) {
        score += 40;
      }
      if (depth <= 2) score += 60;
      score -= depth * 4;

      if (base == slug) {
        score += 140;
      } else if (base.contains(slug)) {
        score += 100;
      } else if (primaryToken.isNotEmpty && base.contains(primaryToken)) {
        score += 90;
      }
      if (base.contains('logo') || base.endsWith('-icon')) {
        score += 35;
      }
      if (desktopIconName != null &&
          base == desktopIconName.toLowerCase()) {
        score += 140;
      }

      if (lower.endsWith('.svg')) {
        score += 90;
      } else if (lower.endsWith('.png')) {
        final dims = await _readPngDimensions(entity);
        if (dims != null) {
          final (w, h) = dims;
          if (w == h && w >= 48) {
            score += 180 + (w.clamp(48, 512) ~/ 2);
          } else if (w != h) {
            score -= 40; // Non-square PNGs are often banners/screenshots
          }
        }
      }

      candidates.add(_ScoredFile(entity.path, score));
    }

    if (candidates.isEmpty) return null;
    candidates.sort((a, b) => b.score.compareTo(a.score));
    return candidates.first.path;
  }

  Future<(int, int)?> _readPngDimensions(File file) async {
    try {
      final raf = await file.open();
      final bytes = await raf.read(24);
      await raf.close();
      if (bytes.length < 24) return null;
      // PNG signature check
      if (bytes[0] != 0x89 || bytes[1] != 0x50 || bytes[2] != 0x4E) return null;
      final data = ByteData.sublistView(Uint8List.fromList(bytes));
      final width = data.getUint32(16, Endian.big);
      final height = data.getUint32(20, Endian.big);
      return (width, height);
    } catch (_) {
      return null;
    }
  }

  /// Moves extracted tarball contents to `<appImageDir>/<slug>/`, links binary,
  /// installs icon, generates `.desktop` entry, and persists metadata.
  Future<LocalAppRecord> install({
    required TarballInspection inspection,
    required String appName,
    required String installBaseDir,
    required String executableRelativeOrAbs,
    String comment = '',
    String categories = 'Utility;',
    bool createBinSymlink = true,
    String? githubRepo,
    String version = 'local',
  }) async {
    _shell.startTask('Installing $appName (Archive)');
    try {
      final slug = DesktopEntryHelper.slugify(appName);
      final targetDir = p.join(installBaseDir, slug);

      final targetDirObj = Directory(targetDir);
      if (await targetDirObj.exists()) {
        await targetDirObj.delete(recursive: true);
      }
      await Directory(installBaseDir).create(recursive: true);

      _shell.updateTaskProgress(0.25, progressLabel: 'Copying extracted files');
      _shell.appendLog('Installing extracted files to $targetDir...');
      await _copyDirectory(Directory(inspection.extractedRoot), targetDirObj);

      // Resolve final executable path inside targetDir
      final relExec = p.isAbsolute(executableRelativeOrAbs)
          ? (p.isWithin(inspection.extractedRoot, executableRelativeOrAbs)
              ? p.relative(executableRelativeOrAbs,
                  from: inspection.extractedRoot)
              : p.basename(executableRelativeOrAbs))
          : executableRelativeOrAbs;
      final finalExecPath = p.join(targetDir, relExec);
      await Process.run('chmod', ['+x', finalExecPath]);

      _shell.updateTaskProgress(0.6, progressLabel: 'Linking binary & icon');

      // Optional symlink in ~/.local/bin
      String? symlinkPath;
      if (createBinSymlink) {
        final binDir = Directory(DesktopEntryHelper.localBinDir);
        if (!await binDir.exists()) {
          await binDir.create(recursive: true);
        }
        symlinkPath = p.join(DesktopEntryHelper.localBinDir, slug);
        final link = Link(symlinkPath);
        if (await link.exists()) await link.delete();
        await link.create(finalExecPath);
        _shell.appendLog('Linked binary to $symlinkPath');
      }

      // Install icon
      String? installedIconPath;
      if (inspection.detectedIcon != null &&
          await File(inspection.detectedIcon!).exists()) {
        final iconsDir = Directory(DesktopEntryHelper.iconsDir);
        if (!await iconsDir.exists()) {
          await iconsDir.create(recursive: true);
        }
        final ext = p.extension(inspection.detectedIcon!).toLowerCase();
        installedIconPath = p.join(DesktopEntryHelper.iconsDir, '$slug$ext');
        await File(inspection.detectedIcon!).copy(installedIconPath);
        _shell.appendLog('Installed icon to $installedIconPath');
      }

      _shell.updateTaskProgress(0.85, progressLabel: 'Creating desktop entry');
      final desktopPath = await DesktopEntryHelper.createDesktopEntry(
        appName: appName,
        execPath: finalExecPath,
        iconPath: installedIconPath,
        comment: comment,
        categories: categories,
        customSlug: 'archdeck-$slug',
      );
      _shell.appendLog('Created desktop entry: $desktopPath');

      // Cleanup temp directory
      try {
        final temp = Directory(inspection.tempDir);
        if (await temp.exists()) await temp.delete(recursive: true);
      } catch (_) {}

      final record = LocalAppRecord(
        id: 'tarball:$slug',
        name: appName,
        source: PackageSource.tarball,
        version: version,
        installPath: targetDir,
        execPath: finalExecPath,
        installedAt: DateTime.now(),
        description: comment,
        iconPath: installedIconPath,
        desktopFilePath: desktopPath,
        symlinkPath: symlinkPath,
        githubRepo: githubRepo?.trim().isNotEmpty == true
            ? _normalizeGithubRepo(githubRepo!.trim())
            : null,
      );

      await _store.upsert(record);
      _shell.appendLog('✓ $appName installed from tarball!', isCommand: true);
      _shell.finishTask(success: true);
      return record;
    } catch (e) {
      _shell.appendLog('✗ Archive installation failed: $e', isError: true);
      _shell.finishTask(success: false);
      rethrow;
    }
  }

  Future<void> _copyDirectory(Directory source, Directory destination) async {
    await destination.create(recursive: true);
    await for (final entity in source.list(followLinks: false)) {
      final newPath = p.join(destination.path, p.basename(entity.path));
      if (entity is Directory) {
        await _copyDirectory(entity, Directory(newPath));
      } else if (entity is File) {
        await entity.copy(newPath);
      } else if (entity is Link) {
        final target = await entity.target();
        await Link(newPath).create(target);
      }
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

  /// Checks GitHub Releases API for updates on Tarball apps with [githubRepo].
  Future<List<UpdateItem>> checkUpdates() async {
    final all = await _store.loadAll();
    final tarballs = all
        .where((e) =>
            e.source == PackageSource.tarball &&
            e.githubRepo != null &&
            e.githubRepo!.contains('/'))
        .toList();

    final updates = <UpdateItem>[];
    for (final app in tarballs) {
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
          final isLinuxAsset = name.contains('linux') ||
              (!name.contains('darwin') &&
                  !name.contains('macos') &&
                  !name.contains('osx') &&
                  !name.contains('win32') &&
                  !name.contains('win64') &&
                  !name.contains('windows'));
          if (isSupportedArchive(name) &&
              isLinuxAsset &&
              (name.contains('x86_64') ||
                  name.contains('amd64') ||
                  name.contains('x64') ||
                  (!name.contains('arm') && !name.contains('aarch64')))) {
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
              source: PackageSource.tarball,
              repository: app.githubRepo,
              downloadUrl: downloadUrl,
            ),
          );
        }
      } catch (_) {}
    }
    return updates;
  }

  /// Downloads, extracts, and replaces an existing Tarball app from GitHub.
  Future<bool> updateFromGitHub(UpdateItem update) async {
    if (update.downloadUrl == null) return false;
    final all = await _store.loadAll();
    final record = all.where((e) => e.id == update.id).firstOrNull;
    if (record == null) return false;

    _shell.startTask('Updating ${update.name} (${update.newVersion})');
    Directory? tmpDir;
    try {
      _shell.updateTaskProgress(0.2, progressLabel: 'Downloading archive...');
      final res = await http.get(Uri.parse(update.downloadUrl!));
      if (res.statusCode != 200) {
        _shell.appendLog(
          'Download failed with HTTP ${res.statusCode}',
          isError: true,
        );
        _shell.finishTask(success: false);
        return false;
      }

      tmpDir = Directory(
        '/tmp/archdeck_tarball_upd_${DateTime.now().millisecondsSinceEpoch}',
      );
      await tmpDir.create(recursive: true);

      final urlFileName =
          p.basename(Uri.parse(update.downloadUrl!).path);
      final archiveFile = File(p.join(tmpDir.path, urlFileName));
      await archiveFile.writeAsBytes(res.bodyBytes);

      _shell.updateTaskProgress(0.55, progressLabel: 'Extracting archive...');
      final inspection = await inspect(archiveFile.path);

      final targetDirObj = Directory(record.installPath);
      if (await targetDirObj.exists()) {
        await targetDirObj.delete(recursive: true);
      }

      _shell.updateTaskProgress(0.8, progressLabel: 'Installing files...');
      await _copyDirectory(Directory(inspection.extractedRoot), targetDirObj);

      final relExec = p.isWithin(record.installPath, record.execPath)
          ? p.relative(record.execPath, from: record.installPath)
          : p.basename(record.execPath);
      final finalExecPath = File(p.join(record.installPath, relExec)).existsSync()
          ? p.join(record.installPath, relExec)
          : (inspection.detectedExecutable != null
              ? p.join(
                  record.installPath,
                  p.relative(inspection.detectedExecutable!,
                      from: inspection.extractedRoot),
                )
              : record.execPath);
      await Process.run('chmod', ['+x', finalExecPath]);

      if (record.symlinkPath != null && finalExecPath != record.execPath) {
        try {
          final link = Link(record.symlinkPath!);
          if (await link.exists()) await link.delete();
          await link.create(finalExecPath);
        } catch (_) {}
      }

      final updated = LocalAppRecord(
        id: record.id,
        name: record.name,
        source: record.source,
        version: update.newVersion,
        installPath: record.installPath,
        execPath: finalExecPath,
        installedAt: DateTime.now(),
        description: record.description,
        iconPath: record.iconPath,
        desktopFilePath: record.desktopFilePath,
        symlinkPath: record.symlinkPath,
        githubRepo: record.githubRepo,
      );
      await _store.upsert(updated);
      try {
        await Directory(inspection.tempDir).delete(recursive: true);
      } catch (_) {}

      _shell.appendLog(
        '✓ Updated ${record.name} to ${update.newVersion}',
        isCommand: true,
      );
      _shell.finishTask(success: true);
      return true;
    } catch (e) {
      _shell.appendLog('Update failed: $e', isError: true);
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

class _ScoredFile {
  const _ScoredFile(this.path, this.score);
  final String path;
  final int score;
}

final tarballServiceProvider = Provider<TarballService>((ref) {
  return TarballService(
    ref.watch(shellServiceProvider.notifier),
    ref.watch(localAppStoreProvider),
  );
});
