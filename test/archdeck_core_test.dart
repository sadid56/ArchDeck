import 'package:archdeck/core/models/package_item.dart';
import 'package:archdeck/core/services/shell_service.dart';
import 'package:archdeck/core/utils/desktop_entry_helper.dart';
import 'package:archdeck/features/tarball/tarball_service.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('ShellService.stripAnsi removes ANSI color sequences', () {
    const raw = '\x1B[1;32m:: Synchronizing package databases...\x1B[0m';
    expect(
      ShellService.stripAnsi(raw),
      ':: Synchronizing package databases...',
    );
  });

  test('DesktopEntryHelper.parseDesktopFile extracts metadata', () {
    const content = '''
[Desktop Entry]
Type=Application
Name=Obsidian
Comment=Knowledge base
Icon=obsidian
Categories=Office;Utility;
Exec=/usr/bin/obsidian %U
''';
    final parsed = DesktopEntryHelper.parseDesktopFile(content);
    expect(parsed.name, 'Obsidian');
    expect(parsed.comment, 'Knowledge base');
    expect(parsed.icon, 'obsidian');
    expect(parsed.categories, 'Office;Utility;');
  });

  test('TarballService.isSupportedArchive recognizes compressed tar formats', () {
    expect(TarballService.isSupportedArchive('app.tar.gz'), isTrue);
    expect(TarballService.isSupportedArchive('app.tar.xz'), isTrue);
    expect(TarballService.isSupportedArchive('app.tar.zst'), isTrue);
    expect(TarballService.isSupportedArchive('app.AppImage'), isFalse);
  });

  test('LocalAppRecord serializes and deserializes cleanly', () {
    final record = LocalAppRecord(
      id: 'appimage:obsidian',
      name: 'Obsidian',
      source: PackageSource.appImage,
      version: 'v1.7.7',
      installPath: '/home/user/Applications/obsidian.AppImage',
      execPath: '/home/user/Applications/obsidian.AppImage',
      installedAt: DateTime.utc(2026, 1, 1),
      githubRepo: 'obsidianmd/obsidian-releases',
    );
    final decoded = LocalAppRecord.fromJson(record.toJson());
    expect(decoded.id, record.id);
    expect(decoded.source, PackageSource.appImage);
    expect(decoded.githubRepo, 'obsidianmd/obsidian-releases');
  });
}
