import 'dart:io';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;
import 'package:tray_manager/tray_manager.dart';
import 'package:window_manager/window_manager.dart';

import '../utils/desktop_entry_helper.dart';
import 'settings_service.dart';

/// Handles XDG Autostart (`~/.config/autostart/archdeck.desktop`),
/// Freedesktop/KDE desktop notifications (`notify-send`),
/// System Tray (`tray_manager`), and background close-to-tray (`window_manager`).
class DesktopIntegrationService with TrayListener, WindowListener {
  DesktopIntegrationService(this._ref);

  final Ref _ref;
  bool _initialized = false;
  VoidCallback? _onShowUpdatesTab;
  Future<void> Function()? _onCheckUpdates;

  static bool get isDesktop =>
      !kIsWeb && (Platform.isLinux || Platform.isMacOS || Platform.isWindows);

  static String get autostartFilePath {
    final home = Platform.environment['HOME'] ?? '/tmp';
    return p.join(home, '.config', 'autostart', 'archdeck.desktop');
  }

  /// Generates XDG Autostart `.desktop` content.
  static String buildAutostartDesktopContent({
    required String execPath,
    bool minimized = true,
  }) {
    final quoted = execPath.contains(' ') ? '"$execPath"' : execPath;
    final execLine = minimized ? '$quoted --minimized' : quoted;
    return '''
[Desktop Entry]
Type=Application
Name=ArchDeck
Comment=Unified Package & Application Manager
Exec=$execLine
Icon=archdeck
Terminal=false
Categories=System;PackageManager;
X-GNOME-Autostart-enabled=true
X-KDE-autostart-after=panel
''';
  }

  /// Creates or removes `~/.config/autostart/archdeck.desktop`.
  static Future<void> syncAutostart({
    required bool enabled,
    bool minimized = true,
  }) async {
    if (kIsWeb || !Platform.isLinux) return;
    final file = File(autostartFilePath);
    if (enabled) {
      if (!await file.parent.exists()) {
        await file.parent.create(recursive: true);
      }
      final content = buildAutostartDesktopContent(
        execPath: Platform.resolvedExecutable,
        minimized: minimized,
      );
      await file.writeAsString(content);
    } else {
      if (await file.exists()) {
        await file.delete();
      }
    }
  }

  /// Sends a native desktop notification when updates are available.
  static Future<void> sendUpdateNotification({
    required int updateCount,
    List<String> sampleNames = const [],
  }) async {
    if (kIsWeb || updateCount <= 0) return;

    final title = updateCount == 1
        ? '1 update available in ArchDeck'
        : '$updateCount updates available in ArchDeck';
    final preview = sampleNames.take(3).join(', ');
    final body = preview.isNotEmpty
        ? '$preview${updateCount > 3 ? ' and ${updateCount - 3} more' : ''}'
        : 'Open ArchDeck Updates to review and install.';

    try {
      if (Platform.isLinux) {
        await Process.run('notify-send', [
          '--app-name=ArchDeck',
          '--icon=system-software-update',
          title,
          body,
        ]);
      } else if (Platform.isMacOS) {
        await Process.run('osascript', [
          '-e',
          'display notification "$body" with title "$title"',
        ]);
      }
    } catch (_) {}
  }

  /// Ensures `~/.local/share/applications/com.example.archdeck.desktop` and
  /// hicolor icons are installed so Wayland compositors (e.g. KDE Plasma)
  /// display the ArchDeck brand icon in the taskbar and titlebar.
  static Future<void> ensureLinuxDesktopIntegration() async {
    if (kIsWeb || !Platform.isLinux) return;
    try {
      final home = DesktopEntryHelper.homeDir;
      final exePath = Platform.resolvedExecutable;
      final exeDir = p.dirname(exePath);
      final assetsDir = p.join(exeDir, 'data', 'flutter_assets', 'assets', 'icon');

      final pngSrc = File(p.join(assetsDir, 'archdeck_icon.png'));
      final svgSrc = File(p.join(assetsDir, 'archdeck_icon.svg'));

      if (await pngSrc.exists()) {
        final pngDir = Directory(p.join(home, '.local', 'share', 'icons', 'hicolor', '256x256', 'apps'));
        await pngDir.create(recursive: true);
        await pngSrc.copy(p.join(pngDir.path, 'com.example.archdeck.png'));
        await pngSrc.copy(p.join(pngDir.path, 'archdeck.png'));
      }
      if (await svgSrc.exists()) {
        final svgDir = Directory(p.join(home, '.local', 'share', 'icons', 'hicolor', 'scalable', 'apps'));
        await svgDir.create(recursive: true);
        await svgSrc.copy(p.join(svgDir.path, 'com.example.archdeck.svg'));
        await svgSrc.copy(p.join(svgDir.path, 'archdeck.svg'));
      }

      final appsDir = Directory(DesktopEntryHelper.applicationsDir);
      await appsDir.create(recursive: true);
      final desktopFile = File(p.join(appsDir.path, 'com.example.archdeck.desktop'));
      final quotedExec = exePath.contains(' ') ? '"$exePath"' : exePath;
      await desktopFile.writeAsString('''
[Desktop Entry]
Type=Application
Name=ArchDeck
Comment=Unified Package & Application Manager
Exec=$quotedExec
Icon=com.example.archdeck
Terminal=false
Categories=System;PackageManager;
StartupNotify=true
StartupWMClass=com.example.archdeck
''');

      try {
        await Process.run('gtk-update-icon-cache', [
          '-f',
          '-t',
          p.join(home, '.local', 'share', 'icons', 'hicolor'),
        ]);
      } catch (_) {}
      await DesktopEntryHelper.refreshDesktopDatabase();
    } catch (_) {}
  }

  /// Initializes `window_manager` and `tray_manager` on desktop platforms.
  Future<void> init({
    required bool startMinimized,
    required VoidCallback onShowUpdatesTab,
    required Future<void> Function() onCheckUpdates,
  }) async {
    if (!isDesktop || _initialized) return;
    _initialized = true;
    _onShowUpdatesTab = onShowUpdatesTab;
    _onCheckUpdates = onCheckUpdates;

    try {
      if (Platform.isLinux) {
        await ensureLinuxDesktopIntegration();
      }
      await windowManager.ensureInitialized();
      windowManager.addListener(this);
      trayManager.addListener(this);

      final settings = _ref.read(settingsProvider);
      await windowManager.setPreventClose(settings.runInBackground);

      if (settings.systemTrayEnabled) {
        await _enableTray(0);
      }
      if (startMinimized && settings.runInBackground) {
        await windowManager.hide();
      }
    } catch (_) {
      // Safe no-op in headless/test environments
    }
  }

  Future<void> applySettings(AppSettings settings, {int updateCount = 0}) async {
    if (!isDesktop || !_initialized) return;
    try {
      await windowManager.setPreventClose(settings.runInBackground);
      if (settings.systemTrayEnabled) {
        await _enableTray(updateCount);
      } else {
        await trayManager.destroy();
      }
    } catch (_) {}
  }

  Future<void> updateTrayBadge(int updateCount) async {
    if (!isDesktop || !_initialized) return;
    final settings = _ref.read(settingsProvider);
    if (!settings.systemTrayEnabled) return;
    await _enableTray(updateCount);
  }

  Future<void> _enableTray(int updateCount) async {
    try {
      await trayManager.setIcon('assets/icon/archdeck_icon.png');
      await trayManager.setContextMenu(
        Menu(
          items: [
            MenuItem(key: 'show', label: 'Open ArchDeck'),
            MenuItem(
              key: 'updates',
              label: updateCount > 0
                  ? 'View Updates ($updateCount)'
                  : 'Check for Updates',
            ),
            MenuItem.separator(),
            MenuItem(key: 'quit', label: 'Quit ArchDeck'),
          ],
        ),
      );
      if (!Platform.isLinux) {
        try {
          await trayManager.setToolTip(
            updateCount > 0
                ? 'ArchDeck — $updateCount updates available'
                : 'ArchDeck — System up to date',
          );
        } catch (_) {}
      }
    } catch (_) {}
  }

  Future<void> _restoreWindow() async {
    final wasVisible = await windowManager.isVisible();
    await windowManager.show();
    await windowManager.focus();
    if (!wasVisible && Platform.isLinux) {
      // Nudge window size by 1px to force Wayland/Impeller to repaint after hide().
      final size = await windowManager.getSize();
      if (size.width > 10 && size.height > 10) {
        await windowManager.setSize(Size(size.width, size.height + 1));
        await Future<void>.delayed(const Duration(milliseconds: 24));
        await windowManager.setSize(size);
      }
      WidgetsBinding.instance.scheduleFrame();
    }
  }

  @override
  void onTrayIconMouseDown() async {
    if (!isDesktop) return;
    final visible = await windowManager.isVisible();
    if (visible) {
      await windowManager.hide();
    } else {
      await _restoreWindow();
    }
  }

  @override
  void onTrayIconRightMouseDown() {
    if (!isDesktop) return;
    trayManager.popUpContextMenu();
  }

  @override
  void onTrayMenuItemClick(MenuItem menuItem) async {
    if (!isDesktop) return;
    switch (menuItem.key) {
      case 'show':
        await _restoreWindow();
        break;
      case 'updates':
        await _restoreWindow();
        _onShowUpdatesTab?.call();
        await _onCheckUpdates?.call();
        break;
      case 'quit':
        await windowManager.setPreventClose(false);
        await trayManager.destroy();
        await windowManager.close();
        break;
    }
  }

  @override
  void onWindowClose() async {
    if (!isDesktop) return;
    final settings = _ref.read(settingsProvider);
    if (settings.runInBackground) {
      await windowManager.hide();
    } else {
      try {
        await trayManager.destroy();
      } catch (_) {}
      await windowManager.destroy();
    }
  }

  void dispose() {
    if (!isDesktop || !_initialized) return;
    windowManager.removeListener(this);
    trayManager.removeListener(this);
  }
}

final desktopIntegrationProvider = Provider<DesktopIntegrationService>((ref) {
  final service = DesktopIntegrationService(ref);
  ref.onDispose(service.dispose);
  return service;
});
