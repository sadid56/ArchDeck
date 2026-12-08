import 'dart:io';

import 'package:flutter/foundation.dart' show compute, kIsWeb;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;

import '../models/package_item.dart';
import '../utils/desktop_entry_helper.dart';

class _IconIndexData {
  _IconIndexData();

  final Map<String, String> pacmanDesktopByPkg = {};
  final Map<String, String> desktopIconByPath = {};
  final Map<String, String> desktopIconByKey = {};
  final Map<String, String> iconByKey = {};
  final Map<String, String> appstreamByShortName = {};
}

Future<_IconIndexData> _buildIconIndexInIsolate(String home) async {
  final data = _IconIndexData();
  await Future.wait([
    _scanAllIconThemes(home, data),
    _scanAllDesktopEntries(home, data),
    _scanPacmanOwnership(data),
  ]);
  return data;
}

Future<void> _scanAllDesktopEntries(String home, _IconIndexData data) async {
  final dirs = [
    p.join(home, '.local', 'share', 'applications'),
    p.join(home, '.local', 'share', 'flatpak', 'exports', 'share', 'applications'),
    '/var/lib/flatpak/exports/share/applications',
    '/var/lib/snapd/desktop/applications',
    '/usr/share/applications',
  ];

  for (final dirPath in dirs) {
    final dir = Directory(dirPath);
    if (!await dir.exists()) continue;
    try {
      await for (final entity in dir.list(followLinks: true)) {
        if (entity is! File || !entity.path.endsWith('.desktop')) continue;
        try {
          final content = await entity.readAsString();
          final parsed = DesktopEntryHelper.parseDesktopFile(content);
          final icon = parsed.icon;
          if (icon == null || icon.isEmpty) continue;

          data.desktopIconByPath[entity.path] = icon;

          final fileStem = p.basenameWithoutExtension(entity.path).toLowerCase();
          data.desktopIconByKey.putIfAbsent(fileStem, () => icon);
          if (fileStem.contains('.')) {
            data.desktopIconByKey.putIfAbsent(fileStem.split('.').last, () => icon);
          }

          if (parsed.name != null && parsed.name!.trim().isNotEmpty) {
            final appName = parsed.name!.trim().toLowerCase();
            data.desktopIconByKey.putIfAbsent(appName, () => icon);
            if (appName.contains(' ')) {
              data.desktopIconByKey.putIfAbsent(
                appName.replaceAll(' ', '-'),
                () => icon,
              );
            }
          }

          if (parsed.exec != null && parsed.exec!.trim().isNotEmpty) {
            final execFirst = parsed.exec!.trim().split(RegExp(r'\s+')).first;
            final binName = p.basename(execFirst).toLowerCase();
            if (binName.isNotEmpty &&
                binName != 'env' &&
                binName != 'flatpak' &&
                binName != 'sh' &&
                binName != 'bash') {
              data.desktopIconByKey.putIfAbsent(binName, () => icon);
            }
          }
        } catch (_) {}
      }
    } catch (_) {}
  }
}

Future<void> _scanPacmanOwnership(_IconIndexData data) async {
  final localDir = Directory('/var/lib/pacman/local');
  if (!await localDir.exists()) return;

  try {
    await for (final entry in localDir.list(followLinks: false)) {
      if (entry is! Directory) continue;
      final dirName = p.basename(entry.path);
      final lastDash = dirName.lastIndexOf('-');
      if (lastDash <= 0) continue;
      final secondDash = dirName.lastIndexOf('-', lastDash - 1);
      if (secondDash <= 0) continue;
      final pkgName = dirName.substring(0, secondDash).toLowerCase();

      final filesFile = File(p.join(entry.path, 'files'));
      if (!await filesFile.exists()) continue;

      try {
        final lines = await filesFile.readAsLines();
        String? bestDesktop;
        for (final line in lines) {
          if (!line.startsWith('usr/share/applications/') ||
              !line.endsWith('.desktop')) {
            continue;
          }
          final candidate = '/$line';
          if (bestDesktop == null ||
              (!p.basename(candidate).startsWith('kcm_') &&
                  p.basename(bestDesktop).startsWith('kcm_'))) {
            bestDesktop = candidate;
          }
        }
        if (bestDesktop != null) {
          data.pacmanDesktopByPkg[pkgName] = bestDesktop;
        }
      } catch (_) {}
    }
  } catch (_) {}
}

Future<void> _scanAllIconThemes(String home, _IconIndexData data) async {
  List<String> themeSubdirs(String root) => [
        p.join(root, '128x128', 'apps'),
        p.join(root, '64x64', 'apps'),
        p.join(root, '256x256', 'apps'),
        p.join(root, '48x48', 'apps'),
        p.join(root, 'scalable', 'apps'),
        p.join(root, '32x32', 'apps'),
      ];

  List<String> breezeSubdirs(String root) => [
        p.join(root, '64'),
        p.join(root, '48'),
        p.join(root, '32'),
        p.join(root, 'scalable'),
      ];

  Future<void> scanDir(String dirPath, {required bool isAppstream}) async {
    final dir = Directory(dirPath);
    if (!await dir.exists()) return;
    try {
      await for (final entity in dir.list(followLinks: true)) {
        if (entity is! File) continue;
        final lower = entity.path.toLowerCase();
        if (!lower.endsWith('.png') && !lower.endsWith('.svg')) continue;

        final stem = p.basenameWithoutExtension(entity.path).toLowerCase();
        final isPng = lower.endsWith('.png');
        final existing = data.iconByKey[stem];
        if (existing == null ||
            (isPng && existing.toLowerCase().endsWith('.svg'))) {
          data.iconByKey[stem] = entity.path;
        }

        if (isAppstream && stem.contains('.')) {
          final parts = stem.split('.');
          const genericSuffixes = {'desktop', 'app', 'client', 'gui', 'linux'};
          final last = parts.last;
          final primary = (genericSuffixes.contains(last) && parts.length >= 2)
              ? parts[parts.length - 2]
              : last;
          void addShort(String key) {
            if (key.length < 2) return;
            final existingShort = data.appstreamByShortName[key];
            if (existingShort == null ||
                (isPng && existingShort.toLowerCase().endsWith('.svg'))) {
              data.appstreamByShortName[key] = entity.path;
            }
          }

          addShort(primary);
          if (parts.length >= 3 && parts[1].length >= 3) {
            data.appstreamByShortName.putIfAbsent(parts[1], () => entity.path);
          }
        }
      }
    } catch (_) {}
  }

  final searchDirs = <String>[
    ...themeSubdirs(p.join(home, '.local', 'share', 'icons', 'hicolor')),
    ...themeSubdirs(
      p.join(home, '.local', 'share', 'flatpak', 'exports', 'share', 'icons', 'hicolor'),
    ),
    ...themeSubdirs('/var/lib/flatpak/exports/share/icons/hicolor'),
    ...themeSubdirs('/usr/share/icons/hicolor'),
    ...breezeSubdirs('/usr/share/icons/breeze/apps'),
    ...breezeSubdirs('/usr/share/icons/breeze-dark/apps'),
    ...breezeSubdirs('/usr/share/icons/breeze/preferences'),
    ...breezeSubdirs('/usr/share/icons/breeze-dark/preferences'),
    ...breezeSubdirs('/usr/share/icons/breeze/devices'),
    ...breezeSubdirs('/usr/share/icons/breeze/status'),
    '/usr/share/pixmaps',
  ];

  for (final dirPath in searchDirs) {
    await scanDir(dirPath, isAppstream: false);
  }

  final appstreamRoot = Directory('/var/lib/flatpak/appstream');
  if (await appstreamRoot.exists()) {
    try {
      await for (final remote in appstreamRoot.list(followLinks: false)) {
        if (remote is! Directory) continue;
        for (final size in const ['128x128', '64x64']) {
          final iconsDir = p.join(remote.path, 'x86_64', 'active', 'icons', size);
          await scanDir(iconsDir, isAppstream: true);
        }
      }
    } catch (_) {}
  }
}

/// Resolves real `.png` / `.svg` application icons from local `.desktop`
/// entries, Pacman package file lists, Freedesktop icon themes, and Flatpak
/// AppStream icon caches.
class AppIconResolver {
  Future<void>? _initFuture;
  final Map<String, String> _pacmanDesktopByPkg = {};
  final Map<String, String> _desktopIconByPath = {};
  final Map<String, String> _desktopIconByKey = {};
  final Map<String, String> _iconByKey = {};
  final Map<String, String> _appstreamByShortName = {};

  /// Ensures the local icon & desktop entry index has been built once.
  Future<void> ensureInitialized() {
    if (kIsWeb) return Future.value();
    return _initFuture ??= _buildIndex();
  }

  /// Rebuilds the index in a background isolate without clearing existing icons
  /// until the new index is ready.
  Future<void> refresh() {
    if (kIsWeb) return Future.value();
    _initFuture = _buildIndex();
    return _initFuture!;
  }

  Future<void> _buildIndex() async {
    final data = await compute(
      _buildIconIndexInIsolate,
      DesktopEntryHelper.homeDir,
    );
    _pacmanDesktopByPkg
      ..clear()
      ..addAll(data.pacmanDesktopByPkg);
    _desktopIconByPath
      ..clear()
      ..addAll(data.desktopIconByPath);
    _desktopIconByKey
      ..clear()
      ..addAll(data.desktopIconByKey);
    _iconByKey
      ..clear()
      ..addAll(data.iconByKey);
    _appstreamByShortName
      ..clear()
      ..addAll(data.appstreamByShortName);
  }

  /// Resolves `iconPath` for each package in [items] that does not already have one.
  Future<List<PackageItem>> resolveForPackages(List<PackageItem> items) async {
    if (kIsWeb || items.isEmpty) return items;
    await ensureInitialized();

    return items.map((item) {
      if (item.iconPath != null && item.iconPath!.isNotEmpty) return item;
      final resolved = resolveIconPath(item);
      if (resolved == null) return item;
      return item.copyWith(iconPath: resolved);
    }).toList();
  }

  /// Resolves a Freedesktop icon name or path (e.g. from `KPlugin.Icon`).
  Future<String?> resolveByName(String? iconName) async {
    if (kIsWeb || iconName == null || iconName.trim().isEmpty) return null;
    await ensureInitialized();
    return _resolveIconValue(iconName);
  }

  /// Synchronously resolves an icon path for [item] using the built index.
  String? resolveIconPath(PackageItem item) {
    if (kIsWeb) return null;

    // 1. Pacman/AUR exact package -> .desktop mapping from /var/lib/pacman/local
    final pkgName = item.name.toLowerCase();
    final ownedDesktop = _pacmanDesktopByPkg[pkgName];
    if (ownedDesktop != null) {
      final iconValue = _desktopIconByPath[ownedDesktop];
      final resolved = _resolveIconValue(iconValue);
      if (resolved != null) return resolved;
    }

    // 2. Candidate keys derived from id & name
    for (final key in _candidateKeys(item)) {
      final desktopIcon = _desktopIconByKey[key];
      final fromDesktop = _resolveIconValue(desktopIcon);
      if (fromDesktop != null) return fromDesktop;

      final direct = _iconByKey[key];
      if (direct != null) return direct;
    }

    // 3. Fallback to Flatpak AppStream short-name match (helpful for uninstalled apps)
    for (final key in _candidateKeys(item)) {
      final appstream = _appstreamByShortName[key];
      if (appstream != null) return appstream;
    }

    return null;
  }

  Iterable<String> _candidateKeys(PackageItem item) sync* {
    final seen = <String>{};
    void add(String raw) {
      final v = raw.trim().toLowerCase();
      if (v.isNotEmpty) seen.add(v);
    }

    final id = item.id.toLowerCase();
    if (!id.contains(':')) {
      add(id);
      if (id.contains('.')) {
        add(id.split('.').last);
      }
    }

    final name = item.name.toLowerCase();
    add(name);

    // Common Arch/AUR package suffixes
    for (final suffix in const [
      '-bin',
      '-git',
      '-appimage',
      '-launcher',
      '-fresh',
      '-still',
      '-desktop',
      '-gtk',
      '-qt',
    ]) {
      if (name.endsWith(suffix) && name.length > suffix.length + 1) {
        add(name.substring(0, name.length - suffix.length));
      }
    }

    // Handle spaces -> hyphens (e.g. Flatpak display names like "OBS Studio")
    if (name.contains(' ')) {
      add(name.replaceAll(' ', '-'));
      add(name.replaceAll(' ', ''));
    }

    // Common Arch/AUR package -> icon stem aliases
    const aliases = <String, String>{
      'obs-studio': 'com.obsproject.studio',
      'visual-studio-code-bin': 'com.visualstudio.code',
      'vscode': 'com.visualstudio.code',
      'btop': 'utilities-system-monitor',
      'htop': 'utilities-system-monitor',
      'fastfetch': 'utilities-terminal',
      'alacritty': 'com.alacritty.alacritty',
      'kitty': 'kitty',
    };
    final alias = aliases[name];
    if (alias != null) add(alias);

    yield* seen;
  }

  String? _resolveIconValue(String? iconValue) {
    if (iconValue == null || iconValue.trim().isEmpty) return null;
    final trimmed = iconValue.trim();

    if (trimmed.startsWith('/')) {
      final lower = trimmed.toLowerCase();
      if ((lower.endsWith('.png') ||
              lower.endsWith('.svg') ||
              lower.endsWith('.jpg') ||
              lower.endsWith('.webp')) &&
          File(trimmed).existsSync()) {
        return trimmed;
      }
      final stem = p.basenameWithoutExtension(trimmed).toLowerCase();
      return _iconByKey[stem];
    }

    final lower = trimmed.toLowerCase();
    final stem = (lower.endsWith('.png') || lower.endsWith('.svg'))
        ? p.basenameWithoutExtension(lower)
        : lower;
    return _iconByKey[stem] ?? _appstreamByShortName[stem];
  }
}

final appIconResolverProvider = Provider<AppIconResolver>((ref) {
  return AppIconResolver();
});
