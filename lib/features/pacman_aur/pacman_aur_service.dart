import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;

import '../../core/models/package_item.dart';
import '../../core/services/settings_service.dart';
import '../../core/services/shell_service.dart';

class PacmanAurService {
  PacmanAurService(this._shell);

  final ShellService _shell;

  static const String _aurRpcBase = 'https://aur.archlinux.org/rpc/v5';

  /// Returns set of foreign (AUR / manually installed) package names via `pacman -Qqm`.
  Future<Set<String>> getForeignPackageNames() async {
    final res = await _shell.runCapture('pacman', ['-Qqm']);
    if (res.exitCode != 0) return {};
    return (res.stdout as String)
        .split('\n')
        .map((e) => e.trim())
        .where((e) => e.isNotEmpty)
        .toSet();
  }

  /// Checks if `[chaotic-aur]` is configured in `/etc/pacman.conf`.
  Future<bool> isChaoticAurEnabled() async {
    if (kIsWeb) return false;
    try {
      final file = File('/etc/pacman.conf');
      if (!await file.exists()) return false;
      final content = await file.readAsString();
      return RegExp(r'^\s*\[chaotic-aur\]', multiLine: true)
          .hasMatch(content);
    } catch (_) {
      return false;
    }
  }

  /// Returns package names available in the `chaotic-aur` repository.
  Future<Set<String>> getChaoticAurPackageNames() async {
    if (!await isChaoticAurEnabled()) return {};
    final res = await _shell.runCapture('pacman', ['-Slq', 'chaotic-aur']);
    if (res.exitCode != 0) return {};
    return (res.stdout as String)
        .split('\n')
        .map((e) => e.trim())
        .where((e) => e.isNotEmpty)
        .toSet();
  }

  /// Searches official Arch repositories (excluding `chaotic-aur`) using `pacman -Ss <query>`.
  Future<List<PackageItem>> searchPacman(String query) async {
    return _searchPacmanInternal(query, onlyChaoticAur: false);
  }

  /// Searches the `chaotic-aur` pre-built repository using `pacman -Ss <query>`.
  Future<List<PackageItem>> searchChaoticAur(String query) async {
    if (!await isChaoticAurEnabled()) return [];
    return _searchPacmanInternal(query, onlyChaoticAur: true);
  }

  /// Fetches Pacman or Chaotic-AUR packages matching an exact list of names
  /// in a single `pacman -Ss` regex invocation.
  Future<List<PackageItem>> searchPacmanExactNames(
    List<String> names, {
    bool onlyChaoticAur = false,
  }) async {
    if (names.isEmpty) return [];
    if (onlyChaoticAur && !await isChaoticAurEnabled()) return [];
    final escaped = names.map(RegExp.escape).join('|');
    return _searchPacmanInternal('^($escaped)\$', onlyChaoticAur: onlyChaoticAur);
  }

  Future<List<PackageItem>> _searchPacmanInternal(
    String query, {
    required bool onlyChaoticAur,
  }) async {
    if (query.trim().isEmpty) return [];
    final res = await _shell.runCapture('pacman', ['-Ss', query.trim()]);
    if (res.exitCode != 0) return [];

    final lines = (res.stdout as String).split('\n');
    final results = <PackageItem>[];

    // Format:
    // extra/firefox 133.0-1 [installed]
    //     Fast, Private & Safe Web Browser
    final headerRegex = RegExp(r'^([^/\s]+)/([^\s]+)\s+([^\s]+)(.*)$');

    for (var i = 0; i < lines.length; i++) {
      final line = lines[i];
      if (line.isEmpty || line.startsWith(' ')) continue;
      final match = headerRegex.firstMatch(line);
      if (match == null) continue;

      final repo = match.group(1)!;
      final name = match.group(2)!;
      final version = match.group(3)!;
      final tail = match.group(4) ?? '';
      final isInstalled = tail.contains('[installed');

      String desc = '';
      if (i + 1 < lines.length && lines[i + 1].startsWith('    ')) {
        desc = lines[i + 1].trim();
        i++;
      }

      final isChaotic = repo == 'chaotic-aur';
      if (onlyChaoticAur != isChaotic) continue;

      results.add(
        PackageItem(
          id: '${isChaotic ? 'chaotic-aur' : 'pacman'}:$repo/$name',
          name: name,
          version: version,
          description: desc,
          source: isChaotic ? PackageSource.chaoticAur : PackageSource.pacman,
          isInstalled: isInstalled,
          repository: repo,
        ),
      );
    }

    return results;
  }

  /// Enriches Pacman / Chaotic-AUR [items] with `installedSize` via a single
  /// `pacman -Si` call (capped at 40 packages for speed).
  Future<List<PackageItem>> enrichPacmanSizes(List<PackageItem> items) async {
    final targets = items
        .where((e) =>
            (e.source == PackageSource.pacman ||
                e.source == PackageSource.chaoticAur) &&
            (e.installedSize == null || e.installedSize!.isEmpty))
        .map((e) => e.name)
        .toSet()
        .take(40)
        .toList();
    if (targets.isEmpty) return items;

    final res = await _shell.runCapture('pacman', ['-Si', ...targets]);
    if (res.exitCode != 0) return items;

    final sizes = <String, String>{};
    for (final block in (res.stdout as String).split('\n\n')) {
      String? name;
      String? size;
      for (final line in block.split('\n')) {
        final idx = line.indexOf(':');
        if (idx <= 0) continue;
        final key = line.substring(0, idx).trim();
        final val = line.substring(idx + 1).trim();
        if (key == 'Name') name = val;
        if (key == 'Installed Size') size = val;
      }
      if (name != null && size != null && size.isNotEmpty) {
        sizes[name] = size;
      }
    }
    if (sizes.isEmpty) return items;

    return items.map((item) {
      if (item.installedSize != null && item.installedSize!.isNotEmpty) {
        return item;
      }
      final size = sizes[item.name];
      return size != null ? item.copyWith(installedSize: size) : item;
    }).toList();
  }

  /// Searches the AUR using the official AUR RPC v5 JSON API.
  Future<List<PackageItem>> searchAur(String query) async {
    if (query.trim().isEmpty) return [];
    try {
      final uri = Uri.parse(
        '$_aurRpcBase/search/${Uri.encodeComponent(query.trim())}',
      );
      final response =
          await http.get(uri).timeout(const Duration(seconds: 12));
      if (response.statusCode != 200) return [];

      final decoded = jsonDecode(response.body) as Map<String, dynamic>;
      final rawResults = decoded['results'] as List<dynamic>? ?? [];
      final installedForeign = await getForeignPackageNames();

      final items = rawResults.whereType<Map<String, dynamic>>().map((pkg) {
        final name = pkg['Name'] as String? ?? '';
        return PackageItem(
          id: 'aur:$name',
          name: name,
          version: pkg['Version'] as String? ?? '',
          description: pkg['Description'] as String? ?? '',
          source: PackageSource.aur,
          isInstalled: installedForeign.contains(name),
          repository: 'aur',
          maintainer: pkg['Maintainer'] as String?,
          url: pkg['URL'] as String?,
          votes: pkg['NumVotes'] as int?,
        );
      }).toList();

      // Sort by AUR popularity/votes descending
      items.sort((a, b) => (b.votes ?? 0).compareTo(a.votes ?? 0));
      return items.take(80).toList();
    } catch (_) {
      return [];
    }
  }

  /// Fetches metadata for a list of exact AUR package names via RPC v5 `info`.
  Future<List<PackageItem>> fetchAurInfo(List<String> names) async {
    if (names.isEmpty) return [];
    try {
      final queryParams = names
          .map((n) => 'arg[]=${Uri.encodeQueryComponent(n)}')
          .join('&');
      final uri = Uri.parse('$_aurRpcBase/info?$queryParams');
      final response =
          await http.get(uri).timeout(const Duration(seconds: 10));
      if (response.statusCode != 200) return [];

      final decoded = jsonDecode(response.body) as Map<String, dynamic>;
      final rawResults = decoded['results'] as List<dynamic>? ?? [];
      final installedForeign = await getForeignPackageNames();

      final items = rawResults.whereType<Map<String, dynamic>>().map((pkg) {
        final name = pkg['Name'] as String? ?? '';
        return PackageItem(
          id: 'aur:$name',
          name: name,
          version: pkg['Version'] as String? ?? '',
          description: pkg['Description'] as String? ?? '',
          source: PackageSource.aur,
          isInstalled: installedForeign.contains(name),
          repository: 'aur',
          maintainer: pkg['Maintainer'] as String?,
          url: pkg['URL'] as String?,
          votes: pkg['NumVotes'] as int?,
        );
      }).toList();

      items.sort((a, b) => (b.votes ?? 0).compareTo(a.votes ?? 0));
      return items;
    } catch (_) {
      return [];
    }
  }

  /// Lists all installed Pacman, Chaotic-AUR, and AUR packages.
  Future<List<PackageItem>> listInstalledPackages() async {
    final results = await Future.wait([
      getForeignPackageNames(),
      getChaoticAurPackageNames(),
      _shell.runCapture('pacman', ['-Qi']),
    ]);
    final foreign = results[0] as Set<String>;
    final chaotic = results[1] as Set<String>;
    final res = results[2] as ProcessResult;
    if (res.exitCode != 0) return [];

    final blocks = (res.stdout as String).split('\n\n');
    final items = <PackageItem>[];

    for (final block in blocks) {
      if (block.trim().isEmpty) continue;
      String? name;
      String? version;
      String? desc;
      String? url;
      String? size;

      for (final line in block.split('\n')) {
        final idx = line.indexOf(':');
        if (idx <= 0) continue;
        final key = line.substring(0, idx).trim();
        final val = line.substring(idx + 1).trim();
        switch (key) {
          case 'Name':
            name = val;
            break;
          case 'Version':
            version = val;
            break;
          case 'Description':
            desc = val;
            break;
          case 'URL':
            url = val;
            break;
          case 'Installed Size':
            size = val;
            break;
        }
      }

      if (name == null || name.isEmpty) continue;
      final isAur = foreign.contains(name);
      final isChaotic = !isAur && chaotic.contains(name);
      final source = isAur
          ? PackageSource.aur
          : isChaotic
              ? PackageSource.chaoticAur
              : PackageSource.pacman;
      final repo = isAur
          ? 'aur'
          : isChaotic
              ? 'chaotic-aur'
              : 'official';

      items.add(
        PackageItem(
          id: '${source.name}:$name',
          name: name,
          version: version ?? '',
          description: desc ?? '',
          source: source,
          isInstalled: true,
          repository: repo,
          url: url,
          installedSize: size,
        ),
      );
    }

    return items;
  }

  /// Installs an official Arch or Chaotic-AUR package using `pkexec pacman -S --noconfirm`.
  /// Strictly prevents partial upgrades (never uses `-Sy`).
  Future<int> installPacman(String packageName, {bool isChaoticAur = false}) {
    return _shell.runStreaming(
      'pacman',
      ['-S', '--noconfirm', packageName],
      usePkexec: true,
      label:
          'Installing $packageName (${isChaoticAur ? 'Chaotic-AUR' : 'Pacman'})',
    );
  }

  /// Enables the Chaotic-AUR repository in `/etc/pacman.conf` with official
  /// keyring & mirrorlist, followed by a full `pacman -Syu`.
  Future<int> setupChaoticAur() {
    const script =
        'pacman-key --recv-key 3056513887B78AEB --keyserver keyserver.ubuntu.com && '
        'pacman-key --lsign-key 3056513887B78AEB && '
        "pacman -U --noconfirm 'https://cdn-mirror.chaotic.cx/chaotic-aur/chaotic-keyring.pkg.tar.zst' 'https://cdn-mirror.chaotic.cx/chaotic-aur/chaotic-mirrorlist.pkg.tar.zst' && "
        "grep -q '\\[chaotic-aur\\]' /etc/pacman.conf || printf '\\n[chaotic-aur]\\nInclude = /etc/pacman.d/chaotic-mirrorlist\\n' >> /etc/pacman.conf && "
        'pacman -Syu --noconfirm';

    return _shell.runStreaming(
      'sh',
      ['-c', script],
      usePkexec: true,
      label: 'Enabling Chaotic-AUR Repository',
    );
  }

  static const Set<String> _coreSystemPackages = {
    'base',
    'linux',
    'linux-lts',
    'linux-zen',
    'systemd',
    'glibc',
    'pacman',
    'bash',
    'coreutils',
    'filesystem',
    'sudo',
    'polkit',
    'dbus',
    'openssl',
    'mesa',
    'wayland',
    'xorg-server',
    'plasma-desktop',
    'sddm',
    'networkmanager',
  };

  /// Checks `pacman -Qi` for reverse dependencies (`Required By`, `Optional For`)
  /// and core system package status before uninstalling [packageName].
  Future<RemovalRiskReport> checkRemovalRisk(String packageName) async {
    final res = await _shell.runCapture('pacman', ['-Qi', packageName]);
    if (res.exitCode != 0) {
      return RemovalRiskReport(
        level: _coreSystemPackages.contains(packageName.toLowerCase())
            ? RemovalRiskLevel.high
            : RemovalRiskLevel.low,
        isCoreSystem: _coreSystemPackages.contains(packageName.toLowerCase()),
      );
    }

    List<String> parseDepList(String raw) {
      final trimmed = raw.trim();
      if (trimmed.isEmpty || trimmed == 'None') return const [];
      return trimmed
          .split(RegExp(r'\s+'))
          .map((e) => e.trim())
          .where((e) => e.isNotEmpty && e != 'None')
          .toList();
    }

    var requiredBy = const <String>[];
    var optionalFor = const <String>[];

    for (final line in (res.stdout as String).split('\n')) {
      final idx = line.indexOf(':');
      if (idx <= 0) continue;
      final key = line.substring(0, idx).trim();
      final val = line.substring(idx + 1).trim();
      if (key == 'Required By') {
        requiredBy = parseDepList(val);
      } else if (key == 'Optional For') {
        optionalFor = parseDepList(val);
      }
    }

    final isCore = _coreSystemPackages.contains(packageName.toLowerCase()) ||
        requiredBy.any((p) => _coreSystemPackages.contains(p.toLowerCase()));

    final level = (isCore || requiredBy.isNotEmpty)
        ? RemovalRiskLevel.high
        : optionalFor.isNotEmpty
            ? RemovalRiskLevel.medium
            : RemovalRiskLevel.low;

    return RemovalRiskReport(
      level: level,
      requiredBy: requiredBy,
      optionalFor: optionalFor,
      isCoreSystem: isCore,
    );
  }

  /// Removes a Pacman or AUR package using `pkexec pacman -Rns --noconfirm`.
  Future<int> removePackage(String packageName) {
    return _shell.runStreaming(
      'pacman',
      ['-Rns', '--noconfirm', packageName],
      usePkexec: true,
      label: 'Removing $packageName',
    );
  }

  /// Installs an AUR package using `paru` or `yay` without `pkexec`.
  Future<int> installAur(String packageName, AurHelper helper) {
    final bin = helper == AurHelper.paru ? 'paru' : 'yay';
    return _shell.runStreaming(
      bin,
      ['-S', '--noconfirm', packageName],
      usePkexec: false,
      label: 'Building & Installing $packageName (AUR via $bin)',
    );
  }

  /// Checks official Arch & Chaotic-AUR updates using `checkupdates` (if available) or `pacman -Qu`.
  Future<List<UpdateItem>> checkPacmanUpdates() async {
    final hasCheckupdates = await _shell.commandExists('checkupdates');
    final chaotic = await getChaoticAurPackageNames();
    final res = hasCheckupdates
        ? await _shell.runCapture('checkupdates', [])
        : await _shell.runCapture('pacman', ['-Qu']);

    if (res.exitCode != 0 && (res.stdout as String).trim().isEmpty) {
      return [];
    }

    final updates = <UpdateItem>[];
    // Format: "pkg 1.0-1 -> 1.1-1"
    final regex = RegExp(r'^([^\s]+)\s+([^\s]+)\s+->\s+([^\s]+)');
    for (final line in (res.stdout as String).split('\n')) {
      final m = regex.firstMatch(line.trim());
      if (m == null) continue;
      final pkgName = m.group(1)!;
      final isChaotic = chaotic.contains(pkgName);
      updates.add(
        UpdateItem(
          id: '${isChaotic ? 'chaotic-aur' : 'pacman'}:$pkgName',
          name: pkgName,
          currentVersion: m.group(2)!,
          newVersion: m.group(3)!,
          source: isChaotic ? PackageSource.chaoticAur : PackageSource.pacman,
          repository: isChaotic ? 'chaotic-aur' : 'official',
        ),
      );
    }
    return updates;
  }

  /// Checks AUR updates using `paru -Qua` or `yay -Qua`.
  Future<List<UpdateItem>> checkAurUpdates(AurHelper helper) async {
    final bin = helper == AurHelper.paru ? 'paru' : 'yay';
    if (!await _shell.commandExists(bin)) return [];

    final res = await _shell.runCapture(bin, ['-Qua']);
    if (res.exitCode != 0 && (res.stdout as String).trim().isEmpty) {
      return [];
    }

    final updates = <UpdateItem>[];
    final regex = RegExp(r'^([^\s]+)\s+([^\s]+)\s+->\s+([^\s]+)');
    for (final line in (res.stdout as String).split('\n')) {
      final m = regex.firstMatch(line.trim());
      if (m == null) continue;
      updates.add(
        UpdateItem(
          id: 'aur:${m.group(1)}',
          name: m.group(1)!,
          currentVersion: m.group(2)!,
          newVersion: m.group(3)!,
          source: PackageSource.aur,
          repository: 'aur',
        ),
      );
    }
    return updates;
  }

  /// Enforces full-system Arch upgrade (`pkexec pacman -Syu --noconfirm`).
  Future<int> upgradeSystem() {
    return _shell.runStreaming(
      'pacman',
      ['-Syu', '--noconfirm'],
      usePkexec: true,
      label: 'Full System Upgrade (pacman -Syu)',
    );
  }

  /// Upgrades AUR packages (`paru -Sua --noconfirm` / `yay -Sua --noconfirm`).
  Future<int> upgradeAur(AurHelper helper) {
    final bin = helper == AurHelper.paru ? 'paru' : 'yay';
    return _shell.runStreaming(
      bin,
      ['-Sua', '--noconfirm'],
      usePkexec: false,
      label: 'Upgrading AUR packages ($bin -Sua)',
    );
  }
}

final pacmanAurServiceProvider = Provider<PacmanAurService>((ref) {
  return PacmanAurService(ref.watch(shellServiceProvider.notifier));
});
