import 'dart:io';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;

import '../../core/services/shell_service.dart';

enum HealthLevel { ok, info, warn, alert, skip }

class ArchNewsItem {
  const ArchNewsItem({
    required this.title,
    required this.link,
    required this.pubDate,
  });

  final String title;
  final String link;
  final String pubDate;
}

class KernelHealth {
  const KernelHealth({
    required this.runningKernel,
    required this.modulesPresent,
    this.installedPackage,
  });

  final String runningKernel;
  final bool modulesPresent;
  final String? installedPackage;
}

class DiskUsageItem {
  const DiskUsageItem({
    required this.mountPoint,
    required this.fsType,
    required this.usedPercent,
    required this.availableGiB,
    required this.level,
  });

  final String mountPoint;
  final String fsType;
  final int usedPercent;
  final double availableGiB;
  final HealthLevel level;
}

class SystemHealthCheckItem {
  const SystemHealthCheckItem({
    required this.label,
    required this.summary,
    required this.level,
    this.details = const [],
  });

  final String label;
  final String summary;
  final HealthLevel level;
  final List<String> details;
}

class CacheStatus {
  const CacheStatus({
    required this.fileCount,
    required this.totalBytes,
    required this.hasPaccache,
  });

  final int fileCount;
  final int totalBytes;
  final bool hasPaccache;

  String get formattedSize {
    if (totalBytes <= 0) return '0 MB';
    const mb = 1024 * 1024;
    const gb = 1024 * mb;
    if (totalBytes >= gb) {
      return '${(totalBytes / gb).toStringAsFixed(2)} GB';
    }
    return '${(totalBytes / mb).toStringAsFixed(1)} MB';
  }
}

class MirrorTestResult {
  const MirrorTestResult({
    required this.host,
    required this.latencyMs,
    required this.ok,
  });

  final String host;
  final int? latencyMs;
  final bool ok;
}

class MirrorStatus {
  const MirrorStatus({
    required this.activeCount,
    required this.hasReflector,
    this.topMirror,
    this.activeUrls = const [],
    this.lastUpdated,
  });

  final int activeCount;
  final bool hasReflector;
  final String? topMirror;
  final List<String> activeUrls;
  final DateTime? lastUpdated;
}

class SnapRevisionItem {
  const SnapRevisionItem({required this.name, required this.revision});
  final String name;
  final String revision;
}

/// Safe Arch Linux maintenance operations across Pacman, AUR, Flatpak, Snap,
/// package cache, and mirrorlist testing/refreshing.
class ArchMaintenanceService {
  ArchMaintenanceService(this._shell);

  final ShellService _shell;

  static const String defaultCacheDir = '/var/cache/pacman/pkg';
  static const String defaultMirrorlistPath = '/etc/pacman.d/mirrorlist';
  static const String defaultPacmanLockPath = '/var/lib/pacman/db.lck';

  /// Lists orphan Pacman & AUR packages (`pacman -Qdtq`).
  Future<List<String>> listOrphans() async {
    final res = await _shell.runCapture('pacman', ['-Qdtq']);
    final out = (res.stdout as String).trim();
    if (out.isEmpty) return [];
    return out
        .split('\n')
        .map((e) => e.trim())
        .where((e) => e.isNotEmpty)
        .toList();
  }

  /// Removes orphan Pacman/AUR packages via `pkexec pacman -Rns --noconfirm`.
  Future<int> removeOrphans(List<String> orphans) async {
    if (orphans.isEmpty) return 0;
    return _shell.runStreaming(
      'pacman',
      ['-Rns', '--noconfirm', ...orphans],
      usePkexec: true,
      label: 'Removing ${orphans.length} orphan packages',
    );
  }

  /// Lists unused Flatpak runtimes/extensions (`flatpak list --unused`).
  Future<List<String>> listFlatpakUnused() async {
    if (!await _shell.commandExists('flatpak')) return [];
    final res = await _shell.runCapture(
      'flatpak',
      ['list', '--unused', '--columns=application'],
    );
    if (res.exitCode != 0) return [];
    return (res.stdout as String)
        .split('\n')
        .map((e) => e.trim())
        .where((e) => e.isNotEmpty && e != 'Application ID')
        .toList();
  }

  /// Removes unused Flatpak runtimes (`flatpak uninstall --unused -y`, no root).
  Future<int> cleanFlatpakUnused() {
    return _shell.runStreaming(
      'flatpak',
      ['uninstall', '--unused', '-y'],
      usePkexec: false,
      label: 'Removing unused Flatpak runtimes',
    );
  }

  /// Lists disabled (old) Snap revisions via `snap list --all`.
  Future<List<SnapRevisionItem>> listSnapOldRevisions() async {
    if (!await _shell.commandExists('snap')) return [];
    final res = await _shell.runCapture('snap', ['list', '--all']);
    if (res.exitCode != 0) return [];

    final items = <SnapRevisionItem>[];
    final rowRegex = RegExp(r'^(\S+)\s+\S+\s+(\S+)\s+\S+\s+\S+\s+(.*)$');
    for (final line in (res.stdout as String).split('\n')) {
      final trimmed = line.trim();
      if (trimmed.isEmpty || trimmed.startsWith('Name ')) continue;
      final m = rowRegex.firstMatch(trimmed);
      if (m == null) continue;
      final notes = m.group(3) ?? '';
      if (notes.contains('disabled')) {
        items.add(SnapRevisionItem(name: m.group(1)!, revision: m.group(2)!));
      }
    }
    return items;
  }

  /// Removes old disabled Snap revisions via `pkexec snap remove <name> --revision=<rev>`.
  Future<int> cleanSnapOldRevisions(List<SnapRevisionItem> items) async {
    int lastCode = 0;
    for (final item in items) {
      final code = await _shell.runStreaming(
        'snap',
        ['remove', item.name, '--revision=${item.revision}'],
        usePkexec: true,
        label: 'Removing old Snap revision ${item.name} (${item.revision})',
      );
      if (code != 0) lastCode = code;
    }
    return lastCode;
  }

  /// Inspects `/var/cache/pacman/pkg` for cached package count and total size.
  Future<CacheStatus> inspectCache({String? overrideCacheDir}) async {
    final hasPaccache = await _shell.commandExists('paccache');
    if (kIsWeb && overrideCacheDir == null) {
      return CacheStatus(
        fileCount: 0,
        totalBytes: 0,
        hasPaccache: hasPaccache,
      );
    }

    final dir = Directory(overrideCacheDir ?? defaultCacheDir);
    if (!await dir.exists()) {
      return CacheStatus(
        fileCount: 0,
        totalBytes: 0,
        hasPaccache: hasPaccache,
      );
    }

    int count = 0;
    int bytes = 0;
    try {
      await for (final entity in dir.list(followLinks: false)) {
        if (entity is File) {
          count++;
          bytes += await entity.length();
        }
      }
    } catch (_) {}

    return CacheStatus(
      fileCount: count,
      totalBytes: bytes,
      hasPaccache: hasPaccache,
    );
  }

  /// Safely cleans package cache: uses `pkexec paccache -rk<keepVersions>` when
  /// `pacman-contrib` is installed, otherwise falls back to `pkexec pacman -Sc --noconfirm`.
  Future<int> cleanCache({int keepVersions = 2}) async {
    if (await _shell.commandExists('paccache')) {
      return _shell.runStreaming(
        'paccache',
        ['-rk$keepVersions'],
        usePkexec: true,
        label: 'Cleaning pacman cache (keeping $keepVersions versions)',
      );
    }
    return _shell.runStreaming(
      'pacman',
      ['-Sc', '--noconfirm'],
      usePkexec: true,
      label: 'Cleaning unused pacman cache (pacman -Sc)',
    );
  }

  /// Inspects `/etc/pacman.d/mirrorlist` for active mirrors and `reflector` availability.
  Future<MirrorStatus> inspectMirrorlist({String? overrideMirrorlistPath}) async {
    final hasReflector = await _shell.commandExists('reflector');
    if (kIsWeb && overrideMirrorlistPath == null) {
      return MirrorStatus(activeCount: 0, hasReflector: hasReflector);
    }

    final file = File(overrideMirrorlistPath ?? defaultMirrorlistPath);
    if (!await file.exists()) {
      return MirrorStatus(activeCount: 0, hasReflector: hasReflector);
    }

    try {
      final stat = await file.stat();
      final lines = await file.readAsLines();
      final servers = <String>[];
      for (final raw in lines) {
        final line = raw.trim();
        if (line.startsWith('Server =') || line.startsWith('Server=')) {
          final url = line.split('=').skip(1).join('=').trim();
          if (url.isNotEmpty) servers.add(url);
        }
      }

      String? topHost;
      if (servers.isNotEmpty) {
        final uri = Uri.tryParse(servers.first.replaceAll(r'$repo', 'core'));
        topHost = uri?.host.isNotEmpty == true ? uri!.host : servers.first;
      }

      return MirrorStatus(
        activeCount: servers.length,
        hasReflector: hasReflector,
        topMirror: topHost,
        activeUrls: servers,
        lastUpdated: stat.modified,
      );
    } catch (_) {
      return MirrorStatus(activeCount: 0, hasReflector: hasReflector);
    }
  }

  /// Measures HTTP latency and health of all active mirrors (up to 20)
  /// concurrently from `/etc/pacman.d/mirrorlist`.
  Future<List<MirrorTestResult>> testMirrors(List<String> mirrorUrls) async {
    final targets = mirrorUrls.take(20).toList();
    return Future.wait(
      targets.map((raw) async {
        final resolved = raw
            .replaceAll(r'$repo', 'core')
            .replaceAll(r'$arch', 'x86_64');
        final uri = Uri.tryParse(resolved);
        if (uri == null || uri.host.isEmpty) {
          return MirrorTestResult(host: raw, latencyMs: null, ok: false);
        }

        final probeUri = raw.contains(r'$repo')
            ? Uri.tryParse('${resolved.replaceAll(RegExp(r'/+$'), '')}/core.db') ??
                uri
            : uri;
        final sw = Stopwatch()..start();
        try {
          final res =
              await http.head(probeUri).timeout(const Duration(seconds: 4));
          sw.stop();
          return MirrorTestResult(
            host: uri.host,
            latencyMs: sw.elapsedMilliseconds,
            ok: res.statusCode < 400,
          );
        } catch (_) {
          sw.stop();
          return MirrorTestResult(
            host: uri.host,
            latencyMs: null,
            ok: false,
          );
        }
      }),
    );
  }

  /// Refreshes `/etc/pacman.d/mirrorlist` using `pkexec reflector`.
  /// Pass [country] (e.g. `'Bangladesh'`) to restrict mirrors to a specific country.
  Future<int> refreshMirrors({int latest = 15, String? country}) {
    final args = <String>[
      if (country != null && country.isNotEmpty) ...['--country', country],
      '--latest',
      '$latest',
      '--protocol',
      'https',
      '--sort',
      'rate',
      '--save',
      defaultMirrorlistPath,
    ];
    return _shell.runStreaming(
      'reflector',
      args,
      usePkexec: true,
      label: country != null
          ? 'Refreshing $country mirrors (reflector)'
          : 'Refreshing fastest Arch mirrors (reflector)',
    );
  }

  /// Fetches the latest [limit] announcements from `https://archlinux.org/feeds/news/`.
  Future<List<ArchNewsItem>> fetchArchNews({int limit = 4}) async {
    try {
      final res = await http
          .get(Uri.parse('https://archlinux.org/feeds/news/'))
          .timeout(const Duration(seconds: 8));
      if (res.statusCode != 200) return [];
      return parseArchNewsRss(res.body, limit: limit);
    } catch (_) {
      return [];
    }
  }

  /// Parses Arch Linux RSS news XML into [ArchNewsItem] entries.
  static List<ArchNewsItem> parseArchNewsRss(String xml, {int limit = 4}) {
    final itemRegex = RegExp(r'<item>([\s\S]*?)</item>', multiLine: true);
    final items = <ArchNewsItem>[];
    for (final m in itemRegex.allMatches(xml)) {
      final block = m.group(1) ?? '';
      final title = _extractTag(block, 'title');
      final link = _extractTag(block, 'link');
      final pubDate = _extractTag(block, 'pubDate');
      if (title.isEmpty) continue;
      items.add(
        ArchNewsItem(
          title: _unescapeXml(title),
          link: link.isNotEmpty ? link : 'https://archlinux.org/news/',
          pubDate: _formatRssDate(pubDate),
        ),
      );
      if (items.length >= limit) break;
    }
    return items;
  }

  static String _extractTag(String block, String tag) {
    final m = RegExp('<$tag>([\\s\\S]*?)</$tag>').firstMatch(block);
    return (m?.group(1) ?? '').trim();
  }

  static String _unescapeXml(String input) => input
      .replaceAll('&amp;', '&')
      .replaceAll('&lt;', '<')
      .replaceAll('&gt;', '>')
      .replaceAll('&quot;', '"')
      .replaceAll('&#39;', "'");

  static String _formatRssDate(String raw) {
    // e.g. "Mon, 02 Dec 2026 10:00:00 +0000" -> "02 Dec 2026"
    final m = RegExp(r'\b(\d{1,2}\s+[A-Za-z]{3}\s+\d{4})\b').firstMatch(raw);
    return m?.group(1) ?? raw;
  }

  /// Checks running kernel (`uname -r`), `/usr/lib/modules/<kernel>` presence,
  /// and installed kernel package version.
  Future<KernelHealth?> checkKernel({String? overrideModulesBase}) async {
    final uname = await _shell.runCapture('uname', ['-r']);
    final kernel = (uname.stdout as String).trim();
    if (uname.exitCode != 0 || kernel.isEmpty) return null;

    bool modulesPresent = true;
    if (!kIsWeb) {
      final modDir = Directory(
        '${overrideModulesBase ?? '/usr/lib/modules'}/$kernel',
      );
      modulesPresent = await modDir.exists();
    }

    String? installedPkg;
    for (final pkg in ['linux', 'linux-lts', 'linux-zen', 'linux-cachyos']) {
      final q = await _shell.runCapture('pacman', ['-Q', pkg]);
      if (q.exitCode == 0) {
        installedPkg = (q.stdout as String).trim();
        break;
      }
    }

    return KernelHealth(
      runningKernel: kernel,
      modulesPresent: modulesPresent,
      installedPackage: installedPkg,
    );
  }

  /// Checks local filesystem capacity via `df -lP -T -k`.
  Future<List<DiskUsageItem>> checkDiskUsage() async {
    final res = await _shell.runCapture('df', [
      '-lP',
      '-T',
      '-k',
      '-x',
      'tmpfs',
      '-x',
      'devtmpfs',
      '-x',
      'squashfs',
      '-x',
      'efivarfs',
      '-x',
      'iso9660',
    ]);
    if (res.exitCode != 0) return [];

    final lines = (res.stdout as String).split('\n').skip(1);
    final items = <DiskUsageItem>[];
    for (final line in lines) {
      final parts = line.trim().split(RegExp(r'\s+'));
      if (parts.length < 7) continue;
      final fsType = parts[1];
      final availKb = int.tryParse(parts[4]) ?? 0;
      final pctStr = parts[5].replaceAll('%', '');
      final pct = int.tryParse(pctStr);
      final mount = parts.sublist(6).join(' ');
      if (pct == null) continue;

      final level = pct >= 98
          ? HealthLevel.alert
          : pct >= 85
              ? HealthLevel.warn
              : HealthLevel.ok;

      items.add(
        DiskUsageItem(
          mountPoint: mount,
          fsType: fsType,
          usedPercent: pct,
          availableGiB: (availKb * 1024) / (1024 * 1024 * 1024),
          level: level,
        ),
      );
    }
    return items;
  }

  /// Runs core `sysup` read-only health checks (Memory, Systemd failed units,
  /// Boot journal errors, Pacman DB integrity, `.pacnew` configs, NTP sync,
  /// and `arch-audit` CVEs).
  Future<List<SystemHealthCheckItem>> runSystemHealthChecks() async {
    final checks = <SystemHealthCheckItem>[];

    // 1. Memory & Swap (/proc/meminfo)
    if (!kIsWeb && await File('/proc/meminfo').exists()) {
      try {
        final mem = <String, int>{};
        for (final line in await File('/proc/meminfo').readAsLines()) {
          final idx = line.indexOf(':');
          if (idx <= 0) continue;
          final key = line.substring(0, idx).trim();
          final val = int.tryParse(
            line.substring(idx + 1).trim().split(RegExp(r'\s+')).first,
          );
          if (val != null) mem[key] = val;
        }
        final total = mem['MemTotal'] ?? 1;
        final avail = mem['MemAvailable'] ?? 0;
        final freeRatio = avail / total;
        final availGiB = (avail / 1048576).toStringAsFixed(1);
        final swapTotal = mem['SwapTotal'] ?? 0;
        final swapFree = mem['SwapFree'] ?? 0;
        final swapUsed = ((swapTotal - swapFree) / 1048576).toStringAsFixed(1);
        checks.add(
          SystemHealthCheckItem(
            label: 'Memory',
            summary:
                '${(freeRatio * 100).round()}% available ($availGiB GiB) · Swap $swapUsed GiB',
            level: freeRatio < 0.10 ? HealthLevel.warn : HealthLevel.ok,
          ),
        );
      } catch (_) {}
    }

    // 2. Systemd failed units (system & user)
    for (final (label, args) in [
      ('Systemd units', ['--failed', '--no-legend', '--plain', '--no-pager']),
      (
        'User units',
        ['--user', '--failed', '--no-legend', '--plain', '--no-pager']
      ),
    ]) {
      final res = await _shell.runCapture('systemctl', args);
      if (res.exitCode == 0) {
        final rows = (res.stdout as String)
            .split('\n')
            .map((e) => e.trim())
            .where((e) => e.isNotEmpty)
            .toList();
        checks.add(
          SystemHealthCheckItem(
            label: label,
            summary:
                rows.isEmpty ? 'No failed units' : '${rows.length} failed unit(s)',
            level: rows.isEmpty ? HealthLevel.ok : HealthLevel.warn,
            details: rows,
          ),
        );
      }
    }

    // 3. Boot journal errors
    final jRes = await _shell.runCapture('journalctl', [
      '--system',
      '-b',
      '--quiet',
      '-p',
      'err',
      '-n',
      '10',
      '--no-pager',
      '-o',
      'cat',
    ]);
    if (jRes.exitCode == 0) {
      final rows = (jRes.stdout as String)
          .split('\n')
          .map((e) => e.trim())
          .where((e) => e.isNotEmpty)
          .toList();
      checks.add(
        SystemHealthCheckItem(
          label: 'Boot journal',
          summary: rows.isEmpty
              ? 'No system error entries this boot'
              : '${rows.length} error(s) in current boot',
          level: rows.isEmpty ? HealthLevel.ok : HealthLevel.warn,
          details: rows,
        ),
      );
    }

    // 4. Pacman DB consistency (pacman -Dkq)
    final dbRes = await _shell.runCapture('pacman', ['-Dkq']);
    if (dbRes.exitCode == 0) {
      checks.add(
        const SystemHealthCheckItem(
          label: 'Package database',
          summary: 'Local consistency check passed',
          level: HealthLevel.ok,
        ),
      );
    } else if (dbRes.exitCode != 127) {
      final errOut = '${dbRes.stderr}\n${dbRes.stdout}'.trim();
      if (errOut.isNotEmpty) {
        checks.add(
          SystemHealthCheckItem(
            label: 'Package database',
            summary: 'Inconsistencies reported',
            level: HealthLevel.warn,
            details: errOut.split('\n'),
          ),
        );
      }
    }

    // 5. Pending .pacnew / .pacsave config files
    final hasPacdiff = await _shell.commandExists('pacdiff');
    if (hasPacdiff) {
      final pRes = await _shell.runCapture('pacdiff', ['-o']);
      if (pRes.exitCode == 0) {
        final rows = (pRes.stdout as String)
            .split('\n')
            .map((e) => e.trim())
            .where((e) => e.isNotEmpty)
            .toList();
        checks.add(
          SystemHealthCheckItem(
            label: 'Config files (.pacnew)',
            summary: rows.isEmpty
                ? 'No pending .pacnew files'
                : '${rows.length} pending file(s)',
            level: rows.isEmpty ? HealthLevel.ok : HealthLevel.warn,
            details: rows,
          ),
        );
      }
    }

    // 6. Time sync (timedatectl)
    final ntpRes = await _shell.runCapture(
      'timedatectl',
      ['show', '-p', 'NTPSynchronized', '--value'],
    );
    if (ntpRes.exitCode == 0) {
      final val = (ntpRes.stdout as String).trim();
      if (val == 'yes' || val == 'no') {
        checks.add(
          SystemHealthCheckItem(
            label: 'Time sync',
            summary: val == 'yes' ? 'Clock synchronized (NTP)' : 'Unsynchronized',
            level: val == 'yes' ? HealthLevel.ok : HealthLevel.warn,
          ),
        );
      }
    }

    // 7. Arch security advisories (arch-audit -c, optional)
    if (await _shell.commandExists('arch-audit')) {
      final auditRes = await _shell.runCapture('arch-audit', ['-c']);
      final rows = (auditRes.stdout as String)
          .split('\n')
          .map((e) => e.trim())
          .where((e) => e.isNotEmpty)
          .toList();
      checks.add(
        SystemHealthCheckItem(
          label: 'Arch advisories',
          summary: rows.isEmpty
              ? 'No vulnerable packages matched'
              : '${rows.length} advisory match(es)',
          level: rows.isEmpty ? HealthLevel.ok : HealthLevel.warn,
          details: rows,
        ),
      );
    }

    return checks;
  }

  /// Checks if `/var/lib/pacman/db.lck` exists and whether `pacman` is running.
  Future<({bool locked, bool processRunning})> checkPacmanLock({
    String? overrideLockPath,
  }) async {
    if (kIsWeb && overrideLockPath == null) {
      return (locked: false, processRunning: false);
    }
    final lockFile = File(overrideLockPath ?? defaultPacmanLockPath);
    final locked = await lockFile.exists();
    if (!locked) return (locked: false, processRunning: false);

    final pgrep = await _shell.runCapture('pgrep', ['-x', 'pacman']);
    final running =
        pgrep.exitCode == 0 && (pgrep.stdout as String).trim().isNotEmpty;
    return (locked: true, processRunning: running);
  }

  /// Removes a stale `/var/lib/pacman/db.lck` via `pkexec rm -f`.
  Future<int> removePacmanLock({String? overrideLockPath}) {
    final target = overrideLockPath ?? defaultPacmanLockPath;
    return _shell.runStreaming(
      'rm',
      ['-f', target],
      usePkexec: true,
      label: 'Removing stale pacman lock ($target)',
    );
  }

  /// Lists pending `.pacnew` / `.pacsave` files via `pacdiff -o` or `find /etc`.
  Future<List<String>> listPacnewFiles() async {
    if (await _shell.commandExists('pacdiff')) {
      final res = await _shell.runCapture('pacdiff', ['-o']);
      if (res.exitCode == 0) {
        return (res.stdout as String)
            .split('\n')
            .map((e) => e.trim())
            .where((e) => e.isNotEmpty)
            .toList();
      }
    }
    final findRes = await _shell.runCapture(
      'find',
      ['/etc', '-name', '*.pacnew', '-o', '-name', '*.pacsave'],
    );
    if (findRes.exitCode != 0 && (findRes.stdout as String).trim().isEmpty) {
      return [];
    }
    return (findRes.stdout as String)
        .split('\n')
        .map((e) => e.trim())
        .where((e) => e.isNotEmpty)
        .toList();
  }

  /// Returns unified diff (`diff -u <original> <pacnew>`) for previewing changes.
  Future<String> diffPacnew(String pacnewPath) async {
    final originalPath = pacnewPath
        .replaceFirst(RegExp(r'\.pacnew$'), '')
        .replaceFirst(RegExp(r'\.pacsave$'), '');
    final res = await _shell.runCapture('diff', ['-u', originalPath, pacnewPath]);
    final out = (res.stdout as String).trim();
    if (out.isNotEmpty) return out;
    final err = (res.stderr as String).trim();
    return err.isNotEmpty ? err : 'No differences found.';
  }

  /// Overwrites the active config file with the `.pacnew` file (`pkexec mv`).
  Future<int> applyPacnew(String pacnewPath) {
    final originalPath = pacnewPath
        .replaceFirst(RegExp(r'\.pacnew$'), '')
        .replaceFirst(RegExp(r'\.pacsave$'), '');
    return _shell.runStreaming(
      'mv',
      ['-f', pacnewPath, originalPath],
      usePkexec: true,
      label: 'Applying $pacnewPath -> $originalPath',
    );
  }

  /// Deletes the `.pacnew` / `.pacsave` file, keeping your current config (`pkexec rm -f`).
  Future<int> removePacnew(String pacnewPath) {
    return _shell.runStreaming(
      'rm',
      ['-f', pacnewPath],
      usePkexec: true,
      label: 'Removing $pacnewPath',
    );
  }
}

final archMaintenanceServiceProvider = Provider<ArchMaintenanceService>((ref) {
  return ArchMaintenanceService(ref.watch(shellServiceProvider.notifier));
});
