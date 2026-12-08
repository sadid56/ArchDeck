import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:archdeck/core/models/package_item.dart';
import 'package:archdeck/core/services/desktop_integration_service.dart';
import 'package:archdeck/core/services/settings_service.dart';
import 'package:archdeck/core/services/shell_service.dart';
import 'package:archdeck/features/error_logs/error_logs_service.dart';
import 'package:archdeck/features/explore/package_repository.dart';
import 'package:archdeck/features/firmware/firmware_service.dart';
import 'package:archdeck/features/flatpak/flatpak_service.dart';
import 'package:archdeck/features/kde_widgets/kde_widgets_service.dart';
import 'package:archdeck/features/maintenance/arch_maintenance_service.dart';
import 'package:archdeck/features/pacman_aur/pacman_aur_service.dart';
import 'package:archdeck/features/snap/snap_service.dart';
import 'package:archdeck/main.dart';
import 'package:shared_preferences/shared_preferences.dart';

class RecordedCall {
  RecordedCall(this.executable, this.arguments, {required this.usePkexec});
  final String executable;
  final List<String> arguments;
  final bool usePkexec;
}

/// Virtual Arch Linux shell simulator for testing all CLI backends on macOS.
class FakeShellService extends ShellService {
  final List<RecordedCall> streamingCalls = [];
  final Set<String> availableBinaries = {
    'pacman',
    'paru',
    'yay',
    'flatpak',
    'snap',
    'checkupdates',
    'fwupdmgr',
    'kpackagetool6',
    'paccache',
    'reflector',
    'pacdiff',
  };

  @override
  Future<bool> commandExists(String binary) async =>
      availableBinaries.contains(binary);

  @override
  Future<ProcessResult> runCapture(
    String executable,
    List<String> arguments, {
    bool usePkexec = false,
    String? workingDirectory,
    Map<String, String>? environment,
  }) async {
    final key = arguments.isEmpty
        ? executable
        : '$executable ${arguments.join(' ')}';

    if (executable == 'pacman' && arguments.firstOrNull == '-Ss') {
      return ProcessResult(
        0,
        0,
        'extra/firefox 133.0-1 [installed]\n'
            '    Fast, Private & Safe Web Browser\n'
            'chaotic-aur/zen-browser-bin 1.0.2-1\n'
            '    Performance oriented Firefox-based browser\n',
        '',
      );
    }
    if (key == 'pacman -Slq chaotic-aur') {
      return ProcessResult(0, 0, 'zen-browser-bin\nvesktop-bin\n', '');
    }
    if (key == 'pacman -Qqm') {
      return ProcessResult(0, 0, 'yay-bin\n', '');
    }
    if (key == 'checkupdates') {
      return ProcessResult(
        0,
        0,
        'firefox 133.0-1 -> 133.0.1-1\n'
            'zen-browser-bin 1.0.2-1 -> 1.0.3-1\n',
        '',
      );
    }
    if (key == 'paru -Qua') {
      return ProcessResult(0, 0, 'yay-bin 12.4.0-1 -> 12.4.2-1\n', '');
    }
    if (key == 'flatpak list --unused --columns=application') {
      return ProcessResult(0, 0, 'org.freedesktop.Platform//23.08\n', '');
    }
    if (executable == 'flatpak' && arguments.firstOrNull == 'list') {
      return ProcessResult(
        0,
        0,
        'Obsidian\tmd.obsidian.Obsidian\t1.7.7\tflathub\tKnowledge base\n',
        '',
      );
    }
    if (executable == 'flatpak' && arguments.firstOrNull == 'search') {
      return ProcessResult(
        0,
        0,
        'VLC\tMedia player\torg.videolan.VLC\t3.0.21\tflathub\n',
        '',
      );
    }
    if (executable == 'flatpak' && arguments.firstOrNull == 'remote-ls') {
      return ProcessResult(
        0,
        0,
        'Obsidian\tmd.obsidian.Obsidian\t1.8.0\tflathub\n',
        '',
      );
    }
    if (key == 'snap list') {
      return ProcessResult(
        0,
        0,
        'Name   Version   Rev   Tracking   Publisher   Notes\n'
            'code   1.95.0    175   latest/stable   vscode*   classic\n',
        '',
      );
    }
    if (executable == 'snap' && arguments.firstOrNull == 'find') {
      return ProcessResult(
        0,
        0,
        'Name   Version   Publisher   Notes   Summary\n'
            'code   1.95.0    vscode*     classic Code editing. Redefined.\n',
        '',
      );
    }
    if (key == 'snap refresh --list') {
      return ProcessResult(
        0,
        0,
        'Name   Version   Rev   Size   Publisher   Notes\n'
            'code   1.96.0    176   120MB  vscode*     classic\n',
        '',
      );
    }
    if (key == 'fwupdmgr get-updates --json') {
      return ProcessResult(
        0,
        0,
        '{"Devices":[{"DeviceId":"abc123","Name":"System Firmware","Version":"1.10","Releases":[{"Version":"1.12"}]}]}',
        '',
      );
    }
    if (key == 'kpackagetool6 --list --type Plasma/Applet') {
      return ProcessResult(
        0,
        0,
        'Listing service types: Plasma/Applet in ~/.local/share/plasma/plasmoids\n'
            'com.github.zren.commandoutput\n',
        '',
      );
    }
    if (key == 'pacman -Qdtq') {
      return ProcessResult(0, 0, 'lib32-oldpkg\nunused-dep\n', '');
    }
    if (key == 'snap list --all') {
      return ProcessResult(
        0,
        0,
        'Name   Version   Rev   Tracking   Publisher   Notes\n'
            'code   1.94.0    174   latest/stable   vscode*   disabled,classic\n'
            'code   1.95.0    175   latest/stable   vscode*   classic\n',
        '',
      );
    }
    if (key == 'uname -r') {
      return ProcessResult(0, 0, '6.12.4-arch1-1\n', '');
    }
    if (key == 'pacman -Q linux') {
      return ProcessResult(0, 0, 'linux 6.12.4.arch1-1\n', '');
    }
    if (executable == 'df') {
      return ProcessResult(
        0,
        0,
        'Filesystem     Type  1024-blocks     Used Available Capacity Mounted on\n'
        '/dev/nvme0n1p2 ext4    104857600 52428800  52428800      50% /\n'
        '/dev/nvme0n1p3 ext4    209715200 188743680 20971520      90% /home\n',
        '',
      );
    }
    if (key == 'timedatectl show -p NTPSynchronized --value') {
      return ProcessResult(0, 0, 'yes\n', '');
    }
    if (key == 'pacdiff -o') {
      return ProcessResult(0, 0, '/etc/pacman.conf.pacnew\n', '');
    }
    if (executable == 'diff') {
      return ProcessResult(
        1,
        0,
        '--- /etc/pacman.conf\n+++ /etc/pacman.conf.pacnew\n@@ -1 +1 @@\n-Old\n+New\n',
        '',
      );
    }
    if (key == 'systemctl --failed --no-legend --plain --no-pager') {
      return ProcessResult(
        0,
        0,
        'bluetooth.service loaded failed failed Bluetooth service\n',
        '',
      );
    }
    if (executable == 'journalctl' && arguments.contains('-o')) {
      return ProcessResult(
        0,
        0,
        '{"__REALTIME_TIMESTAMP":"1700000000000000","_SYSTEMD_UNIT":"bluetooth.service","MESSAGE":"Failed to start Bluetooth","PRIORITY":"3"}\n',
        '',
      );
    }

    return ProcessResult(0, 0, '', '');
  }

  @override
  Future<int> runStreaming(
    String executable,
    List<String> arguments, {
    bool usePkexec = false,
    String? workingDirectory,
    Map<String, String>? environment,
    String? label,
  }) async {
    streamingCalls.add(
      RecordedCall(executable, arguments, usePkexec: usePkexec),
    );
    return 0;
  }
}

class _TestablePacmanAurService extends PacmanAurService {
  _TestablePacmanAurService(super.shell, {required this.chaoticEnabled});
  final bool chaoticEnabled;

  @override
  Future<bool> isChaoticAurEnabled() async => chaoticEnabled;
}

void main() {
  test('Virtual Pacman & Chaotic-AUR search, install, and safety rules', () async {
    final shell = FakeShellService();
    final service = _TestablePacmanAurService(shell, chaoticEnabled: true);

    final official = await service.searchPacman('firefox');
    expect(official.length, 1);
    expect(official.first.name, 'firefox');
    expect(official.first.source, PackageSource.pacman);
    expect(official.first.isInstalled, isTrue);

    final chaotic = await service.searchChaoticAur('zen');
    expect(chaotic.length, 1);
    expect(chaotic.first.name, 'zen-browser-bin');
    expect(chaotic.first.source, PackageSource.chaoticAur);

    await service.installPacman('neovim');
    expect(shell.streamingCalls.last.executable, 'pacman');
    expect(shell.streamingCalls.last.arguments, ['-S', '--noconfirm', 'neovim']);
    expect(shell.streamingCalls.last.usePkexec, isTrue);

    await service.upgradeSystem();
    expect(shell.streamingCalls.last.arguments, ['-Syu', '--noconfirm']);
    expect(shell.streamingCalls.last.usePkexec, isTrue);

    await service.installAur('yay-bin', AurHelper.paru);
    expect(shell.streamingCalls.last.executable, 'paru');
    expect(shell.streamingCalls.last.usePkexec, isFalse);

    final updates = await service.checkPacmanUpdates();
    expect(updates.length, 2);
    expect(updates[0].source, PackageSource.pacman);
    expect(updates[1].source, PackageSource.chaoticAur);

    final aurUpdates = await service.checkAurUpdates(AurHelper.paru);
    expect(aurUpdates.length, 1);
    expect(aurUpdates.first.source, PackageSource.aur);
  });

  test('Virtual Flatpak search, install (--user), and updates', () async {
    final shell = FakeShellService();
    final flatpak = FlatpakService(shell);

    final results = await flatpak.search('vlc');
    expect(results.length, 1);
    expect(results.first.id, 'org.videolan.VLC');
    expect(results.first.source, PackageSource.flatpak);

    await flatpak.install('org.videolan.VLC');
    expect(shell.streamingCalls.last.executable, 'flatpak');
    expect(
      shell.streamingCalls.last.arguments,
      ['install', '--user', '-y', 'flathub', 'org.videolan.VLC'],
    );
    expect(shell.streamingCalls.last.usePkexec, isFalse);

    final updates = await flatpak.checkUpdates();
    expect(updates.length, 1);
    expect(updates.first.name, 'Obsidian');
  });

  test('Virtual Snap search, classic confinement, and updates', () async {
    final shell = FakeShellService();
    final snap = SnapService(shell);

    final results = await snap.search('code');
    expect(results.length, 1);
    expect(results.first.isClassic, isTrue);
    expect(results.first.isInstalled, isTrue);

    await snap.install('code', classic: true);
    expect(shell.streamingCalls.last.executable, 'snap');
    expect(shell.streamingCalls.last.arguments, ['install', '--classic', 'code']);
    expect(shell.streamingCalls.last.usePkexec, isTrue);

    final updates = await snap.checkUpdates();
    expect(updates.length, 1);
    expect(updates.first.name, 'code');
  });

  testWidgets('ArchDeckApp renders all tabs cleanly at desktop size',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    tester.view.physicalSize = const Size(1280, 820);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          shellServiceProvider.overrideWith((ref) => FakeShellService()),
          isKdeEnvironmentProvider.overrideWith((ref) async => true),
        ],
        child: const ArchDeckApp(),
      ),
    );
    await tester.pump(const Duration(milliseconds: 200));

    expect(find.text('ArchDeck'), findsOneWidget);
    expect(find.text('Explore'), findsWidgets);
    expect(find.text('Widgets'), findsOneWidget);

    // Navigate through all tabs including KDE Widgets
    await tester.tap(find.text('Widgets'));
    await tester.pump(const Duration(milliseconds: 200));
    expect(find.text('KDE Store'), findsOneWidget);

    await tester.tap(find.text('Installed').first);
    await tester.pump(const Duration(milliseconds: 200));
    expect(find.text('Refresh'), findsWidgets);
    expect(find.text('All Sources'), findsWidgets);

    await tester.tap(find.text('Local Installer'));
    await tester.pump(const Duration(milliseconds: 200));
    expect(find.text('Drop .AppImage or .tar.* here'), findsOneWidget);

    await tester.tap(find.text('Updates'));
    await tester.pump(const Duration(milliseconds: 200));
    expect(find.text('Check Updates'), findsOneWidget);

    await tester.tap(find.text('Maintenance'));
    await tester.pump(const Duration(milliseconds: 200));
    expect(find.text('Orphan & Unused Packages'), findsOneWidget);
    expect(find.text('Flatpak Unused Runtimes'), findsOneWidget);

    await tester.tap(find.text('Error Logs'));
    await tester.pump(const Duration(milliseconds: 200));
    expect(find.text('System Errors'), findsOneWidget);

    await tester.tap(find.text('Settings'));
    await tester.pump(const Duration(milliseconds: 200));
    expect(find.text('Theme Mode'), findsOneWidget);

    await tester.drag(find.byType(ListView).last, const Offset(0, -600));
    await tester.pump(const Duration(milliseconds: 200));
    expect(find.text('System & Background'), findsOneWidget);
    expect(find.text('Firmware'), findsOneWidget);
  });

  test('Autostart .desktop generator and background settings work', () async {
    final content = DesktopIntegrationService.buildAutostartDesktopContent(
      execPath: '/usr/bin/archdeck',
      minimized: true,
    );
    expect(content, contains('Exec=/usr/bin/archdeck --minimized'));
    expect(content, contains('X-KDE-autostart-after=panel'));

    SharedPreferences.setMockInitialValues({});
    final notifier = SettingsNotifier(FakeShellService());
    await notifier.setSystemTrayEnabled(false);
    await notifier.setRunInBackground(true);
    await notifier.setUpdateNotifications(true);
    await notifier.setAutoStart(true);
    await notifier.setCheckIntervalMinutes(30);

    expect(notifier.state.systemTrayEnabled, isFalse);
    expect(notifier.state.runInBackground, isTrue);
    expect(notifier.state.updateNotifications, isTrue);
    expect(notifier.state.autoStart, isTrue);
    expect(notifier.state.checkIntervalMinutes, 30);
  });

  test('Virtual Firmware (fwupdmgr) and KDE Widgets (DE-safe) work', () async {
    final shell = FakeShellService();
    final firmware = FirmwareService(shell);

    final fwUpdates = await firmware.checkUpdates();
    expect(fwUpdates.length, 1);
    expect(fwUpdates.first.name, 'System Firmware');
    expect(fwUpdates.first.currentVersion, '1.10');
    expect(fwUpdates.first.newVersion, '1.12');
    expect(fwUpdates.first.source, PackageSource.firmware);

    await firmware.updateAll();
    expect(shell.streamingCalls.last.executable, 'fwupdmgr');
    expect(shell.streamingCalls.last.arguments, ['update', '-y']);
    expect(shell.streamingCalls.last.usePkexec, isTrue);

    // Create a temporary mock plasmoid directory with metadata.json
    final tmpDir = await Directory.systemTemp.createTemp('pkgbay_plasmoids_');
    final widgetDir = Directory('${tmpDir.path}/com.github.zren.commandoutput');
    await widgetDir.create(recursive: true);
    await File('${widgetDir.path}/metadata.json').writeAsString('''
{
  "KPlugin": {
    "Id": "com.github.zren.commandoutput",
    "Name": "Command Output",
    "Version": "14",
    "Description": "Run a command and display its output"
  }
}
''');

    final kdeWidgets = KdeWidgetsService(shell);
    final installed =
        await kdeWidgets.listInstalled(overridePlasmoidsDir: tmpDir.path);
    expect(installed.length, 1);
    expect(installed.first.name, 'Command Output');
    expect(installed.first.version, '14');
    expect(installed.first.source, PackageSource.kdeWidget);

    await kdeWidgets.remove('com.github.zren.commandoutput');
    expect(shell.streamingCalls.last.executable, 'kpackagetool6');
    expect(
      shell.streamingCalls.last.arguments,
      ['--type', 'Plasma/Applet', '--remove', 'com.github.zren.commandoutput'],
    );
    expect(shell.streamingCalls.last.usePkexec, isFalse);

    // Verify safe no-op on GNOME / non-KDE DEs
    shell.availableBinaries.remove('kpackagetool6');
    expect(
      await kdeWidgets.listInstalled(overridePlasmoidsDir: tmpDir.path),
      isEmpty,
    );

    await tmpDir.delete(recursive: true);
  });

  test('Virtual Arch Maintenance (orphans, cache, mirrors) works', () async {
    final shell = FakeShellService();
    final maint = ArchMaintenanceService(shell);

    // 1. Orphans
    final orphans = await maint.listOrphans();
    expect(orphans, ['lib32-oldpkg', 'unused-dep']);
    await maint.removeOrphans(orphans);
    expect(shell.streamingCalls.last.executable, 'pacman');
    expect(
      shell.streamingCalls.last.arguments,
      ['-Rns', '--noconfirm', 'lib32-oldpkg', 'unused-dep'],
    );
    expect(shell.streamingCalls.last.usePkexec, isTrue);

    // 2. Cache check & clean (paccache then fallback pacman -Sc)
    final cacheDir = await Directory.systemTemp.createTemp('pkgbay_cache_');
    await File('${cacheDir.path}/pkg1.pkg.tar.zst').writeAsBytes([1, 2, 3, 4]);
    final cacheStatus = await maint.inspectCache(overrideCacheDir: cacheDir.path);
    expect(cacheStatus.fileCount, 1);
    expect(cacheStatus.totalBytes, 4);
    expect(cacheStatus.hasPaccache, isTrue);

    await maint.cleanCache(keepVersions: 2);
    expect(shell.streamingCalls.last.executable, 'paccache');
    expect(shell.streamingCalls.last.arguments, ['-rk2']);
    expect(shell.streamingCalls.last.usePkexec, isTrue);

    shell.availableBinaries.remove('paccache');
    await maint.cleanCache();
    expect(shell.streamingCalls.last.executable, 'pacman');
    expect(shell.streamingCalls.last.arguments, ['-Sc', '--noconfirm']);
    expect(shell.streamingCalls.last.usePkexec, isTrue);
    await cacheDir.delete(recursive: true);

    // 3. Mirrorlist check & reflector refresh
    final mirrorFile =
        File('${Directory.systemTemp.path}/pkgbay_mirrorlist_test');
    await mirrorFile.writeAsString(
      '## Arch Linux\n'
      '# Server = https://disabled.example.com/\n'
      'Server = https://geo.mirror.pkgbuild.com/\$repo/os/\$arch\n'
      'Server = https://mirror.rackspace.com/archlinux/\$repo/os/\$arch\n',
    );
    final mirrorStatus =
        await maint.inspectMirrorlist(overrideMirrorlistPath: mirrorFile.path);
    expect(mirrorStatus.activeCount, 2);
    expect(mirrorStatus.topMirror, 'geo.mirror.pkgbuild.com');
    expect(mirrorStatus.hasReflector, isTrue);

    await maint.refreshMirrors(latest: 15);
    expect(shell.streamingCalls.last.executable, 'reflector');
    expect(shell.streamingCalls.last.usePkexec, isTrue);
    await mirrorFile.delete();

    // 4. Flatpak unused runtimes & Snap old revisions
    final flatpakUnused = await maint.listFlatpakUnused();
    expect(flatpakUnused, ['org.freedesktop.Platform//23.08']);
    await maint.cleanFlatpakUnused();
    expect(shell.streamingCalls.last.executable, 'flatpak');
    expect(shell.streamingCalls.last.arguments, ['uninstall', '--unused', '-y']);
    expect(shell.streamingCalls.last.usePkexec, isFalse);

    final snapOld = await maint.listSnapOldRevisions();
    expect(snapOld.length, 1);
    expect(snapOld.first.name, 'code');
    expect(snapOld.first.revision, '174');
    await maint.cleanSnapOldRevisions(snapOld);
    expect(shell.streamingCalls.last.executable, 'snap');
    expect(shell.streamingCalls.last.arguments, ['remove', 'code', '--revision=174']);
    expect(shell.streamingCalls.last.usePkexec, isTrue);
  });

  testWidgets('Dynamic source dropdown hides missing Snap and Settings guards paru/yay',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    tester.view.physicalSize = const Size(1280, 820);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    final fakeShell = FakeShellService()..availableBinaries.remove('snap');

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          shellServiceProvider.overrideWith((ref) => fakeShell),
          availableBackendsProvider.overrideWith(
            (ref) async => const AvailableBackends(
              hasPacman: true,
              hasParu: true,
              hasYay: true,
              hasChaoticAur: false,
              hasFlatpak: true,
              hasSnap: false,
            ),
          ),
        ],
        child: const ArchDeckApp(),
      ),
    );
    await tester.pump(const Duration(milliseconds: 200));

    // Open Explore dropdown and verify Snap & Chaotic-AUR are hidden
    await tester.tap(find.text('All Sources'));
    await tester.pump(const Duration(milliseconds: 200));
    expect(find.text('Pacman'), findsOneWidget);
    expect(find.text('Flatpak'), findsOneWidget);
    expect(find.text('Snap'), findsNothing);
    expect(find.text('Chaotic-AUR'), findsNothing);

    // Select Pacman to close the MenuAnchor overlay
    await tester.tap(find.text('Pacman'));
    await tester.pump(const Duration(milliseconds: 200));

    // Navigate to Settings and verify paru/yay conflict guard notice
    await tester.tap(find.text('Settings'));
    await tester.pump(const Duration(milliseconds: 200));
    await tester.drag(find.byType(ListView).last, const Offset(0, -150));
    await tester.pump(const Duration(milliseconds: 200));
    expect(
      find.textContaining('Both paru & yay detected'),
      findsOneWidget,
    );
  });

  test('Virtual sysup checks (Arch News, Kernel, Disk, Health) work', () async {
    final shell = FakeShellService();
    final maint = ArchMaintenanceService(shell);

    // 1. Arch Linux News RSS parser (last 4)
    const sampleRss = '''
<rss><channel>
  <item><title>News 1 &amp; Fix</title><link>https://archlinux.org/news/1</link><pubDate>Mon, 01 Dec 2026 10:00:00 +0000</pubDate></item>
  <item><title>News 2</title><link>https://archlinux.org/news/2</link><pubDate>Tue, 02 Dec 2026 10:00:00 +0000</pubDate></item>
  <item><title>News 3</title><link>https://archlinux.org/news/3</link><pubDate>Wed, 03 Dec 2026 10:00:00 +0000</pubDate></item>
  <item><title>News 4</title><link>https://archlinux.org/news/4</link><pubDate>Thu, 04 Dec 2026 10:00:00 +0000</pubDate></item>
  <item><title>News 5</title><link>https://archlinux.org/news/5</link><pubDate>Fri, 05 Dec 2026 10:00:00 +0000</pubDate></item>
</channel></rss>
''';
    final news = ArchMaintenanceService.parseArchNewsRss(sampleRss, limit: 4);
    expect(news.length, 4);
    expect(news.first.title, 'News 1 & Fix');
    expect(news.first.pubDate, '01 Dec 2026');

    // 2. Kernel check
    final modBase = await Directory.systemTemp.createTemp('archdeck_mods_');
    await Directory('${modBase.path}/6.12.4-arch1-1').create();
    final kernel = await maint.checkKernel(overrideModulesBase: modBase.path);
    expect(kernel, isNotNull);
    expect(kernel!.runningKernel, '6.12.4-arch1-1');
    expect(kernel.modulesPresent, isTrue);
    expect(kernel.installedPackage, 'linux 6.12.4.arch1-1');
    await modBase.delete(recursive: true);

    // 3. Disk usage check
    final disks = await maint.checkDiskUsage();
    expect(disks.length, 2);
    expect(disks[0].mountPoint, '/');
    expect(disks[0].usedPercent, 50);
    expect(disks[0].level, HealthLevel.ok);
    expect(disks[1].mountPoint, '/home');
    expect(disks[1].usedPercent, 90);
    expect(disks[1].level, HealthLevel.warn);

    // 4. System health checks (NTP, DB, systemd, etc.)
    final checks = await maint.runSystemHealthChecks();
    expect(
      checks.any((c) => c.label == 'Time sync' && c.level == HealthLevel.ok),
      isTrue,
    );
    expect(
      checks.any(
        (c) => c.label == 'Package database' && c.level == HealthLevel.ok,
      ),
      isTrue,
    );

    // 5. Pacman lock indicator & unlock
    final lockFile = File('${Directory.systemTemp.path}/archdeck_db.lck');
    await lockFile.writeAsString('');
    final lockStatus =
        await maint.checkPacmanLock(overrideLockPath: lockFile.path);
    expect(lockStatus.locked, isTrue);
    expect(lockStatus.processRunning, isFalse);
    await maint.removePacmanLock(overrideLockPath: lockFile.path);
    expect(shell.streamingCalls.last.executable, 'rm');
    expect(shell.streamingCalls.last.arguments, ['-f', lockFile.path]);
    expect(shell.streamingCalls.last.usePkexec, isTrue);
    await lockFile.delete();

    // 6. .pacnew merge system (list, diff, apply, remove)
    final pacnews = await maint.listPacnewFiles();
    expect(pacnews, ['/etc/pacman.conf.pacnew']);
    final diff = await maint.diffPacnew('/etc/pacman.conf.pacnew');
    expect(diff, contains('+New'));

    await maint.applyPacnew('/etc/pacman.conf.pacnew');
    expect(shell.streamingCalls.last.executable, 'mv');
    expect(
      shell.streamingCalls.last.arguments,
      ['-f', '/etc/pacman.conf.pacnew', '/etc/pacman.conf'],
    );
    expect(shell.streamingCalls.last.usePkexec, isTrue);

    await maint.removePacnew('/etc/pacman.conf.pacnew');
    expect(shell.streamingCalls.last.executable, 'rm');
    expect(
      shell.streamingCalls.last.arguments,
      ['-f', '/etc/pacman.conf.pacnew'],
    );
    expect(shell.streamingCalls.last.usePkexec, isTrue);
  });

  test('Virtual Error Logs (systemctl & journalctl) work', () async {
    final shell = FakeShellService();
    final errLogs = ErrorLogsService(shell);

    final failed = await errLogs.listFailedServices();
    expect(failed.length, 1);
    expect(failed.first.unit, 'bluetooth.service');
    expect(failed.first.isUser, isFalse);

    final journal = await errLogs.fetchJournalLogs(LogScope.system);
    expect(journal.length, 1);
    expect(journal.first.unit, 'bluetooth.service');
    expect(journal.first.message, 'Failed to start Bluetooth');
    expect(journal.first.severity, ErrorSeverity.important);
    expect(
      SystemLogEntry.classifySeverity(
        priority: 3,
        unit: 'kernel',
        message: 'ACPI BIOS Error (bug): Could not resolve symbol',
      ),
      ErrorSeverity.ignorable,
    );

    await errLogs.restartUnit('bluetooth.service', isUser: false);
    expect(shell.streamingCalls.last.executable, 'systemctl');
    expect(shell.streamingCalls.last.arguments, ['restart', 'bluetooth.service']);
    expect(shell.streamingCalls.last.usePkexec, isTrue);

    await errLogs.restartUnit('pipewire.service', isUser: true);
    expect(
      shell.streamingCalls.last.arguments,
      ['--user', 'restart', 'pipewire.service'],
    );
    expect(shell.streamingCalls.last.usePkexec, isFalse);
  });
}
