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
  });

  final AurHelper aurHelper;
  final String appImageDir;
  final ThemeMode themeMode;
  final int seedColorValue;
  final bool createBinSymlink;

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
  }) {
    return AppSettings(
      aurHelper: aurHelper ?? this.aurHelper,
      appImageDir: appImageDir ?? this.appImageDir,
      themeMode: themeMode ?? this.themeMode,
      seedColorValue: seedColorValue ?? this.seedColorValue,
      createBinSymlink: createBinSymlink ?? this.createBinSymlink,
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
          ),
        ) {
    _load();
  }

  final ShellService _shell;

  static const _keyAurHelper = 'pkgbay_aur_helper';
  static const _keyAppImageDir = 'pkgbay_appimage_dir';
  static const _keyThemeMode = 'pkgbay_theme_mode';
  static const _keySeedColor = 'pkgbay_seed_color';
  static const _keyCreateSymlink = 'pkgbay_create_bin_symlink';

  Future<void> _load() async {
    final prefs = await SharedPreferences.getInstance();

    AurHelper helper = AurHelper.paru;
    final savedHelper = prefs.getString(_keyAurHelper);
    if (savedHelper != null) {
      helper = savedHelper == 'yay' ? AurHelper.yay : AurHelper.paru;
    } else {
      // Auto-detect installed AUR helper on first launch.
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

    final createSymlink = prefs.getBool(_keyCreateSymlink) ?? true;

    state = AppSettings(
      aurHelper: helper,
      appImageDir: savedDir,
      themeMode: themeMode,
      seedColorValue: seedColor,
      createBinSymlink: createSymlink,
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
}

final settingsProvider =
    StateNotifierProvider<SettingsNotifier, AppSettings>((ref) {
  return SettingsNotifier(ref.watch(shellServiceProvider.notifier));
});
