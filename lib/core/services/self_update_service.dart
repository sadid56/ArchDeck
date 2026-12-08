import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;
import 'package:path/path.dart' as p;

import 'shell_service.dart';

class AppReleaseInfo {
  const AppReleaseInfo({
    required this.tagName,
    required this.version,
    required this.downloadUrl,
    required this.releaseUrl,
    this.releaseNotes = '',
  });

  final String tagName;
  final String version;
  final String downloadUrl;
  final String releaseUrl;
  final String releaseNotes;
}

class SelfUpdateState {
  const SelfUpdateState({
    this.isChecking = false,
    this.isUpdating = false,
    this.availableUpdate,
    this.error,
  });

  final bool isChecking;
  final bool isUpdating;
  final AppReleaseInfo? availableUpdate;
  final String? error;

  SelfUpdateState copyWith({
    bool? isChecking,
    bool? isUpdating,
    AppReleaseInfo? availableUpdate,
    bool clearUpdate = false,
    String? error,
  }) {
    return SelfUpdateState(
      isChecking: isChecking ?? this.isChecking,
      isUpdating: isUpdating ?? this.isUpdating,
      availableUpdate:
          clearUpdate ? null : (availableUpdate ?? this.availableUpdate),
      error: error,
    );
  }
}

class SelfUpdateNotifier extends StateNotifier<SelfUpdateState> {
  SelfUpdateNotifier(this._shell) : super(const SelfUpdateState());

  final ShellService _shell;

  static const String currentVersion = String.fromEnvironment(
    'ARCHDECK_VERSION',
    defaultValue: '1.0.0',
  );

  static const String _latestReleaseApi =
      'https://api.github.com/repos/sadid56/ArchDeck/releases/latest';

  static bool isNewerVersion(String remote, String local) {
    List<int> parse(String v) => v
        .trim()
        .replaceFirst(RegExp(r'^v', caseSensitive: false), '')
        .split('+')
        .first
        .split('.')
        .map((s) => int.tryParse(s.replaceAll(RegExp(r'[^0-9]'), '')) ?? 0)
        .toList();

    final r = parse(remote);
    final l = parse(local);
    final len = r.length > l.length ? r.length : l.length;
    for (var i = 0; i < len; i++) {
      final rv = i < r.length ? r[i] : 0;
      final lv = i < l.length ? l[i] : 0;
      if (rv > lv) return true;
      if (rv < lv) return false;
    }
    return false;
  }

  Future<AppReleaseInfo?> checkForUpdate() async {
    if (kIsWeb) return null;
    state = state.copyWith(isChecking: true, error: null);

    try {
      final res = await http.get(
        Uri.parse(_latestReleaseApi),
        headers: {'Accept': 'application/vnd.github+json'},
      ).timeout(const Duration(seconds: 10));

      if (res.statusCode != 200) {
        state = state.copyWith(
          isChecking: false,
          error: 'GitHub API returned HTTP ${res.statusCode}',
        );
        return null;
      }

      final json = jsonDecode(res.body) as Map<String, dynamic>;
      final tagName = (json['tag_name'] as String? ?? '').trim();
      final htmlUrl = (json['html_url'] as String? ?? '').trim();
      final body = (json['body'] as String? ?? '').trim();

      if (tagName.isEmpty || !isNewerVersion(tagName, currentVersion)) {
        state = state.copyWith(isChecking: false, clearUpdate: true);
        return null;
      }

      final assets = json['assets'] as List<dynamic>? ?? [];
      String? downloadUrl;
      for (final asset in assets.whereType<Map<String, dynamic>>()) {
        final name = (asset['name'] as String? ?? '').toLowerCase();
        if (name.endsWith('.tar.gz') && name.contains('linux-x86_64')) {
          downloadUrl = asset['browser_download_url'] as String?;
          break;
        }
      }

      if (downloadUrl == null || downloadUrl.isEmpty) {
        state = state.copyWith(isChecking: false, clearUpdate: true);
        return null;
      }

      final info = AppReleaseInfo(
        tagName: tagName,
        version: tagName.replaceFirst(RegExp(r'^v', caseSensitive: false), ''),
        downloadUrl: downloadUrl,
        releaseUrl: htmlUrl,
        releaseNotes: body,
      );
      state = state.copyWith(isChecking: false, availableUpdate: info);
      return info;
    } catch (e) {
      state = state.copyWith(isChecking: false, error: e.toString());
      return null;
    }
  }

  /// Downloads the latest ArchDeck release tarball, extracts it, replaces the
  /// running bundle, and relaunches ArchDeck.
  Future<bool> applyUpdate() async {
    final update = state.availableUpdate;
    if (update == null || kIsWeb || !Platform.isLinux) return false;

    final exePath = Platform.resolvedExecutable;
    if (exePath.contains('/build/linux/')) {
      state = state.copyWith(
        error:
            'Running from Flutter build directory. Pull via git or install a release bundle.',
      );
      return false;
    }

    state = state.copyWith(isUpdating: true, error: null);
    _shell.startTask('Updating ArchDeck to ${update.tagName}');

    final tmpRoot = Directory(
      '/tmp/archdeck_self_update_${DateTime.now().millisecondsSinceEpoch}',
    );
    try {
      await tmpRoot.create(recursive: true);
      final archiveFile = File(p.join(tmpRoot.path, 'archdeck.tar.gz'));
      final extractDir = Directory(p.join(tmpRoot.path, 'extracted'));
      await extractDir.create(recursive: true);

      _shell.updateTaskProgress(0.05, progressLabel: 'Connecting to GitHub...');
      _shell.appendLog('Downloading ${update.downloadUrl}...');
      final client = http.Client();
      try {
        final req = http.Request('GET', Uri.parse(update.downloadUrl));
        final streamed =
            await client.send(req).timeout(const Duration(seconds: 20));
        if (streamed.statusCode != 200) {
          _shell.appendLog(
            'Download failed with HTTP ${streamed.statusCode}',
            isError: true,
          );
          _shell.finishTask(success: false);
          state = state.copyWith(isUpdating: false);
          return false;
        }

        final totalBytes = streamed.contentLength ?? 0;
        var receivedBytes = 0;
        final sink = archiveFile.openWrite();
        var lastUiUpdate = DateTime.fromMillisecondsSinceEpoch(0);

        await for (final chunk in streamed.stream) {
          sink.add(chunk);
          receivedBytes += chunk.length;

          final now = DateTime.now();
          if (now.difference(lastUiUpdate).inMilliseconds >= 80 ||
              (totalBytes > 0 && receivedBytes >= totalBytes)) {
            lastUiUpdate = now;
            final recvMb = (receivedBytes / (1024 * 1024)).toStringAsFixed(1);
            if (totalBytes > 0) {
              final totalMb = (totalBytes / (1024 * 1024)).toStringAsFixed(1);
              final ratio = (receivedBytes / totalBytes).clamp(0.0, 1.0);
              _shell.updateTaskProgress(
                0.05 + ratio * 0.70,
                progressLabel: '$recvMb MiB / $totalMb MiB',
              );
            } else {
              _shell.updateTaskProgress(
                null,
                progressLabel: '$recvMb MiB downloaded',
              );
            }
          }
        }
        await sink.flush();
        await sink.close();
      } finally {
        client.close();
      }

      _shell.updateTaskProgress(0.80, progressLabel: 'Extracting archive...');
      _shell.appendLog('Extracting ${update.tagName}...');
      final tarRes = await _shell.runCapture(
        'tar',
        ['-xzf', archiveFile.path, '-C', extractDir.path],
      );
      if (tarRes.exitCode != 0) {
        _shell.appendLog('Extraction failed: ${tarRes.stderr}', isError: true);
        _shell.finishTask(success: false);
        state = state.copyWith(isUpdating: false);
        return false;
      }

      final installDir = p.dirname(exePath);
      final escapedExtract = extractDir.path.replaceAll("'", "'\\''");
      final escapedInstall = installDir.replaceAll("'", "'\\''");
      final escapedExe = exePath.replaceAll("'", "'\\''");
      final escapedTmp = tmpRoot.path.replaceAll("'", "'\\''");

      _shell.updateTaskProgress(0.9, progressLabel: 'Installing & restarting...');
      _shell.appendLog('Replacing $installDir and restarting ArchDeck...');

      final needsRoot = !installDir.startsWith(
        Platform.environment['HOME'] ?? '/home',
      );
      final cmdScript =
          'sleep 0.6 && cp -rf \'$escapedExtract\'/. \'$escapedInstall\'/ && '
          'chmod +x \'$escapedExe\' && rm -rf \'$escapedTmp\' && '
          'nohup \'$escapedExe\' >/dev/null 2>&1 &';

      if (needsRoot) {
        await Process.start(
          'pkexec',
          ['sh', '-c', cmdScript],
          mode: ProcessStartMode.detached,
        );
      } else {
        await Process.start(
          'sh',
          ['-c', cmdScript],
          mode: ProcessStartMode.detached,
        );
      }

      _shell.finishTask(success: true);
      state = state.copyWith(isUpdating: false, clearUpdate: true);
      await Future<void>.delayed(const Duration(milliseconds: 250));
      exit(0);
    } catch (e) {
      _shell.appendLog('Self-update failed: $e', isError: true);
      _shell.finishTask(success: false);
      state = state.copyWith(isUpdating: false, error: e.toString());
      return false;
    }
  }
}

final selfUpdateProvider =
    StateNotifierProvider<SelfUpdateNotifier, SelfUpdateState>((ref) {
  return SelfUpdateNotifier(ref.watch(shellServiceProvider.notifier));
});
