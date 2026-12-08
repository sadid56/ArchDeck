import 'dart:io';

import 'package:path/path.dart' as p;

/// Parsed metadata from an existing `.desktop` file.
class ParsedDesktopEntry {
  const ParsedDesktopEntry({
    this.name,
    this.comment,
    this.icon,
    this.categories,
    this.exec,
    this.terminal = false,
  });

  final String? name;
  final String? comment;
  final String? icon;
  final String? categories;
  final String? exec;
  final bool terminal;
}

/// Helper for generating Freedesktop `.desktop` entries and refreshing
/// desktop databases (including KDE Plasma's `kbuildsycoca`).
class DesktopEntryHelper {
  static String get homeDir => Platform.environment['HOME'] ?? '/tmp';

  static String get applicationsDir =>
      p.join(homeDir, '.local', 'share', 'applications');

  static String get iconsDir => p.join(homeDir, '.local', 'share', 'icons');

  static String get localBinDir => p.join(homeDir, '.local', 'bin');

  static String slugify(String input) {
    final cleaned = input
        .toLowerCase()
        .replaceAll(RegExp(r'[^a-z0-9]+'), '-')
        .replaceAll(RegExp(r'^-+|-+$'), '');
    return cleaned.isEmpty ? 'archdeck-app' : cleaned;
  }

  /// Parses key=value pairs from the `[Desktop Entry]` section.
  static ParsedDesktopEntry parseDesktopFile(String content) {
    String? name;
    String? comment;
    String? icon;
    String? categories;
    String? exec;
    bool terminal = false;
    bool inDesktopEntry = false;

    for (final rawLine in content.split('\n')) {
      final line = rawLine.trim();
      if (line.isEmpty || line.startsWith('#')) continue;
      if (line.startsWith('[')) {
        inDesktopEntry = line == '[Desktop Entry]';
        continue;
      }
      if (!inDesktopEntry) continue;
      final idx = line.indexOf('=');
      if (idx <= 0) continue;
      final key = line.substring(0, idx).trim();
      final value = line.substring(idx + 1).trim();
      switch (key) {
        case 'Name':
          name ??= value;
          break;
        case 'Comment':
          comment ??= value;
          break;
        case 'Icon':
          icon ??= value;
          break;
        case 'Categories':
          categories ??= value;
          break;
        case 'Exec':
          exec ??= value;
          break;
        case 'Terminal':
          terminal = value.toLowerCase() == 'true';
          break;
      }
    }

    return ParsedDesktopEntry(
      name: name,
      comment: comment,
      icon: icon,
      categories: categories,
      exec: exec,
      terminal: terminal,
    );
  }

  /// Generates a valid `.desktop` file in `~/.local/share/applications/`
  /// and refreshes the desktop database.
  static Future<String> createDesktopEntry({
    required String appName,
    required String execPath,
    String? iconPath,
    String comment = '',
    String categories = 'Utility;',
    bool terminal = false,
    String? customSlug,
    String? execPrefix,
  }) async {
    final dir = Directory(applicationsDir);
    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }

    final slug = customSlug ?? 'archdeck-${slugify(appName)}';
    final desktopPath = p.join(applicationsDir, '$slug.desktop');

    // Quote Exec path if it contains spaces.
    final quotedExec = execPath.contains(' ') ? '"$execPath"' : execPath;
    final fullExec = (execPrefix != null && execPrefix.trim().isNotEmpty)
        ? '${execPrefix.trim()} $quotedExec'
        : quotedExec;

    final buffer = StringBuffer()
      ..writeln('[Desktop Entry]')
      ..writeln('Type=Application')
      ..writeln('Name=$appName')
      ..writeln('Exec=$fullExec')
      ..writeln('Terminal=${terminal ? 'true' : 'false'}')
      ..writeln('Categories=$categories')
      ..writeln('StartupNotify=true')
      ..writeln('X-ArchDeck-Managed=true');

    if (comment.trim().isNotEmpty) {
      buffer.writeln('Comment=${comment.trim()}');
    }
    if (iconPath != null && iconPath.trim().isNotEmpty) {
      buffer.writeln('Icon=$iconPath');
    }

    final tmpFile = File('$desktopPath.tmp');
    await tmpFile.writeAsString(buffer.toString(), flush: true);
    await Process.run('chmod', ['+x', tmpFile.path]);
    await tmpFile.rename(desktopPath);
    await refreshDesktopDatabase();
    return desktopPath;
  }

  /// Removes a `.desktop` file and refreshes the desktop database.
  static Future<void> removeDesktopEntry(String desktopFilePath) async {
    final file = File(desktopFilePath);
    if (await file.exists()) {
      await file.delete();
      await refreshDesktopDatabase();
    }
  }

  /// Runs `update-desktop-database` and KDE `kbuildsycoca6` / `kbuildsycoca5`
  /// if present on the system.
  static Future<void> refreshDesktopDatabase() async {
    try {
      await Process.run('update-desktop-database', [applicationsDir]);
    } catch (_) {}
    for (final cmd in ['kbuildsycoca6', 'kbuildsycoca5']) {
      try {
        final which = await Process.run('which', [cmd]);
        if (which.exitCode == 0) {
          await Process.run(cmd, []);
          break;
        }
      } catch (_) {}
    }
  }
}
