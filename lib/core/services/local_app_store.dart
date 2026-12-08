import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;

import '../models/package_item.dart';
import '../utils/desktop_entry_helper.dart';

/// Persists locally integrated AppImage and Tarball applications in
/// `~/.local/share/archdeck/local_apps.json`.
class LocalAppStore {
  static String get _storeFilePath => p.join(
        DesktopEntryHelper.homeDir,
        '.local',
        'share',
        'archdeck',
        'local_apps.json',
      );

  Future<List<LocalAppRecord>> loadAll() async {
    if (kIsWeb) return [];
    try {
      final file = File(_storeFilePath);
      if (!await file.exists()) return [];
      final raw = await file.readAsString();
      if (raw.trim().isEmpty) return [];
      final decoded = jsonDecode(raw) as List<dynamic>;
      return decoded
          .whereType<Map<String, dynamic>>()
          .map(LocalAppRecord.fromJson)
          .toList();
    } catch (_) {
      return [];
    }
  }

  Future<void> saveAll(List<LocalAppRecord> records) async {
    final file = File(_storeFilePath);
    if (!await file.parent.exists()) {
      await file.parent.create(recursive: true);
    }
    final encoded = const JsonEncoder.withIndent('  ')
        .convert(records.map((e) => e.toJson()).toList());
    await file.writeAsString(encoded);
  }

  Future<void> upsert(LocalAppRecord record) async {
    final all = await loadAll();
    final idx = all.indexWhere((e) => e.id == record.id);
    if (idx >= 0) {
      all[idx] = record;
    } else {
      all.add(record);
    }
    await saveAll(all);
  }

  Future<void> remove(String id) async {
    final all = await loadAll();
    final targetIdx = all.indexWhere((e) => e.id == id);
    if (targetIdx < 0) return;

    final record = all[targetIdx];

    // Delete installed binary or extracted directory
    final installEntity = FileSystemEntity.typeSync(record.installPath);
    if (installEntity == FileSystemEntityType.directory) {
      final dir = Directory(record.installPath);
      if (await dir.exists()) await dir.delete(recursive: true);
    } else if (installEntity == FileSystemEntityType.file) {
      final file = File(record.installPath);
      if (await file.exists()) await file.delete();
    }

    // Delete symlink if created
    if (record.symlinkPath != null && record.symlinkPath!.isNotEmpty) {
      final link = Link(record.symlinkPath!);
      if (await link.exists()) await link.delete();
    }

    // Delete icon if managed
    if (record.iconPath != null && record.iconPath!.isNotEmpty) {
      final icon = File(record.iconPath!);
      if (await icon.exists()) await icon.delete();
    }

    // Delete .desktop entry
    if (record.desktopFilePath != null && record.desktopFilePath!.isNotEmpty) {
      await DesktopEntryHelper.removeDesktopEntry(record.desktopFilePath!);
    }

    all.removeAt(targetIdx);
    await saveAll(all);
  }
}

final localAppStoreProvider = Provider<LocalAppStore>((ref) => LocalAppStore());
