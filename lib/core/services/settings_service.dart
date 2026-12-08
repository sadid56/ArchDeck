import 'dart:io';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;
import 'package:shared_preferences/shared_preferences.dart';

import '../theme/app_theme.dart';
import 'shell_service.dart';

enum AurHelper { paru, yay }

class AppSettings {
  const AppSettings({
    required this.aurHelper,
    required this.appImageDir,
    required this.themeMode,
    required this.seedColorValue,
    required this.createBinSymlink,
    required this.systemTrayEnabled,
    required this.runInBackground,
    required this.updateNotifications,
    required this.autoStart,
    required this.checkIntervalMinutes,
  });

  final AurHelper aurHelper;
  final String appImageDir;
  final ThemeMode themeMode;
  final int seedColorValue;
  final bool createBinSymlink;
  final bool systemTrayEnabled;
  final bool runInBackground;
  final bool updateNotifications;
  final bool autoStart;
  final int checkIntervalMinutes;

  Color get seedColor => Color(seedColorValue);

  static String get defaultAppImageDir {
    if (kIsWeb) return '~/Applications';
    final home = Platform.environment['HOME'] ?? '/tmp';
    return p.join(home, 'Applications');
  }

  AppSettings copyWith({
    AurHelper? aurHelper,
    String? appImageDir,
    ThemeMode? themeMode,
    int? seedColorValue,
    bool? createBinSymlink,
    bool? systemTrayEnabled,
    bool? runInBackground,
    bool? updateNotifications,
    bool? autoStart,
    int? checkIntervalMinutes,
  }) {
    return AppSettings(
      aurHelper: aurHelper ?? this.aurHelper,
      appImageDir: appImageDir ?? this.appImageDir,
      themeMode: themeMode ?? this.themeMode,
      seedColorValue: seedColorValue ?? this.seedColorValue,
      createBinSymlink: createBinSymlink ?? this.createBinSymlink,
      systemTrayEnabled: systemTrayEnabled ?? this.systemTrayEnabled,
      runInBackground: runInBackground ?? this.runInBackground,
      updateNotifications: updateNotifications ?? this.updateNotifications,
      autoStart: autoStart ?? this.autoStart,
      checkIntervalMinutes: checkIntervalMinutes ?? this.checkIntervalMinutes,
    );
  }
}

class SettingsNotifier extends StateNotifier<AppSettings> {
  SettingsNotifier(this._shell)
      : super(
          AppSettings(
            aurHelper: AurHelper.paru,
            appImageDir: AppSettings.defaultAppImageDir,
            themeMode: ThemeMode.dark,
            seedColorValue: AppTheme.defaultSeedColor.toARGB32(),
            createBinSymlink: true,
            systemTrayEnabled: true,
            runInBackground: true,
            updateNotifications: true,
            autoStart: false,
            checkIntervalMinutes: 60,
          ),
        ) {
    _load();
  }

  final ShellService _shell;

  static const _keyAurHelper = 'archdeck_aur_helper';
  static const _keyAppImageDir = 'archdeck_appimage_dir';
  static const _keyThemeMode = 'archdeck_theme_mode';
  static const _keySeedColor = 'archdeck_seed_color';
  static const _keyCreateSymlink = 'archdeck_create_bin_symlink';
  static const _keySystemTray = 'archdeck_system_tray';
  static const _keyRunInBackground = 'archdeck_run_in_background';
  static const _keyUpdateNotifications = 'archdeck_update_notifications';
  static const _keyAutoStart = 'archdeck_auto_start';
  static const _keyCheckInterval = 'archdeck_check_interval_minutes';

  Future<void> _load() async {
    final prefs = await SharedPreferences.getInstance();

    AurHelper helper = AurHelper.paru;
    final savedHelper = prefs.getString(_keyAurHelper);
    if (savedHelper != null) {
      helper = savedHelper == 'yay' ? AurHelper.yay : AurHelper.paru;
    } else {
      final hasParu = await _shell.commandExists('paru');
      if (!hasParu && await _shell.commandExists('yay')) {
        helper = AurHelper.yay;
      }
    }

    final savedDir =
        prefs.getString(_keyAppImageDir) ?? AppSettings.defaultAppImageDir;

    final themeIndex = prefs.getInt(_keyThemeMode);
    final themeMode = themeIndex != null &&
            themeIndex >= 0 &&
            themeIndex < ThemeMode.values.length
        ? ThemeMode.values[themeIndex]
        : ThemeMode.dark;

    final seedColor =
        prefs.getInt(_keySeedColor) ?? AppTheme.defaultSeedColor.toARGB32();

    state = AppSettings(
      aurHelper: helper,
      appImageDir: savedDir,
      themeMode: themeMode,
      seedColorValue: seedColor,
      createBinSymlink: prefs.getBool(_keyCreateSymlink) ?? true,
      systemTrayEnabled: prefs.getBool(_keySystemTray) ?? true,
      runInBackground: prefs.getBool(_keyRunInBackground) ?? true,
      updateNotifications: prefs.getBool(_keyUpdateNotifications) ?? true,
      autoStart: prefs.getBool(_keyAutoStart) ?? false,
      checkIntervalMinutes: prefs.getInt(_keyCheckInterval) ?? 60,
    );
  }

  Future<void> setAurHelper(AurHelper helper) async {
    state = state.copyWith(aurHelper: helper);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_keyAurHelper, helper.name);
  }

  Future<void> setAppImageDir(String dir) async {
    state = state.copyWith(appImageDir: dir);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_keyAppImageDir, dir);
  }

  Future<void> setThemeMode(ThemeMode mode) async {
    state = state.copyWith(themeMode: mode);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(_keyThemeMode, mode.index);
  }

  Future<void> setSeedColor(Color color) async {
    state = state.copyWith(seedColorValue: color.toARGB32());
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(_keySeedColor, color.toARGB32());
  }

  Future<void> setCreateBinSymlink(bool value) async {
    state = state.copyWith(createBinSymlink: value);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_keyCreateSymlink, value);
  }

  Future<void> setSystemTrayEnabled(bool value) async {
    state = state.copyWith(systemTrayEnabled: value);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_keySystemTray, value);
  }

  Future<void> setRunInBackground(bool value) async {
    state = state.copyWith(runInBackground: value);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_keyRunInBackground, value);
  }

  Future<void> setUpdateNotifications(bool value) async {
    state = state.copyWith(updateNotifications: value);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_keyUpdateNotifications, value);
  }

  Future<void> setAutoStart(bool value) async {
    state = state.copyWith(autoStart: value);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_keyAutoStart, value);
  }

  Future<void> setCheckIntervalMinutes(int minutes) async {
    state = state.copyWith(checkIntervalMinutes: minutes);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(_keyCheckInterval, minutes);
  }
}

final settingsProvider =
    StateNotifierProvider<SettingsNotifier, AppSettings>((ref) {
  return SettingsNotifier(ref.watch(shellServiceProvider.notifier));
});
