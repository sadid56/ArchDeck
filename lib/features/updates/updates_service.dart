import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/models/package_item.dart';
import '../../core/services/desktop_integration_service.dart';
import '../../core/services/self_update_service.dart';
import '../../core/services/settings_service.dart';
import '../appimage/appimage_service.dart';
import '../flatpak/flatpak_service.dart';
import '../pacman_aur/pacman_aur_service.dart';
import '../snap/snap_service.dart';
import '../tarball/tarball_service.dart';

class UpdatesState {
  const UpdatesState({
    this.updates = const [],
    this.isChecking = false,
    this.isUpdating = false,
    this.lastChecked,
    this.error,
  });

  final List<UpdateItem> updates;
  final bool isChecking;
  final bool isUpdating;
  final DateTime? lastChecked;
  final String? error;

  UpdatesState copyWith({
    List<UpdateItem>? updates,
    bool? isChecking,
    bool? isUpdating,
    DateTime? lastChecked,
    String? error,
  }) {
    return UpdatesState(
      updates: updates ?? this.updates,
      isChecking: isChecking ?? this.isChecking,
      isUpdating: isUpdating ?? this.isUpdating,
      lastChecked: lastChecked ?? this.lastChecked,
      error: error,
    );
  }
}

class UpdatesNotifier extends StateNotifier<UpdatesState> {
  UpdatesNotifier(this._ref) : super(const UpdatesState());

  final Ref _ref;
  Timer? _backgroundTimer;

  void configureBackgroundChecks(AppSettings settings) {
    _backgroundTimer?.cancel();
    _backgroundTimer = null;
    if (!settings.runInBackground) return;

    final interval = Duration(
      minutes: settings.checkIntervalMinutes.clamp(15, 1440),
    );
    _backgroundTimer = Timer.periodic(interval, (_) {
      checkAll(notifyIfUpdates: settings.updateNotifications);
    });
  }

  @override
  void dispose() {
    _backgroundTimer?.cancel();
    super.dispose();
  }

  Future<void> checkAll({bool notifyIfUpdates = false}) async {
    state = state.copyWith(isChecking: true, error: null);
    try {
      final pacmanAur = _ref.read(pacmanAurServiceProvider);
      final flatpak = _ref.read(flatpakServiceProvider);
      final snap = _ref.read(snapServiceProvider);
      final appImage = _ref.read(appImageServiceProvider);
      final tarball = _ref.read(tarballServiceProvider);
      final settings = _ref.read(settingsProvider);

      final results = await Future.wait([
        pacmanAur.checkPacmanUpdates(),
        pacmanAur.checkAurUpdates(settings.aurHelper),
        flatpak.checkUpdates(),
        snap.checkUpdates(),
        appImage.checkUpdates(),
        tarball.checkUpdates(),
      ]);
      await _ref.read(selfUpdateProvider.notifier).checkForUpdate();

      final all = results.expand((e) => e).toList();
      state = state.copyWith(
        updates: all,
        isChecking: false,
        lastChecked: DateTime.now(),
      );

      await _ref.read(desktopIntegrationProvider).updateTrayBadge(all.length);

      if (notifyIfUpdates &&
          all.isNotEmpty &&
          settings.updateNotifications) {
        await DesktopIntegrationService.sendUpdateNotification(
          updateCount: all.length,
          sampleNames: all.map((u) => u.name).toList(),
        );
      }
    } catch (e) {
      state = state.copyWith(
        isChecking: false,
        error: e.toString(),
      );
    }
  }

  /// Performs a safe unified upgrade across all sources:
  /// 1. Full system upgrade (`pkexec pacman -Syu --noconfirm`) — never partial!
  /// 2. AUR upgrade (`paru -Sua` / `yay -Sua`)
  /// 3. Flatpak update (`flatpak update -y`)
  /// 4. GitHub AppImage updates
  Future<void> updateAll() async {
    if (state.isUpdating) return;
    state = state.copyWith(isUpdating: true);

    final pacmanAur = _ref.read(pacmanAurServiceProvider);
    final flatpak = _ref.read(flatpakServiceProvider);
    final snap = _ref.read(snapServiceProvider);
    final appImage = _ref.read(appImageServiceProvider);
    final tarball = _ref.read(tarballServiceProvider);
    final settings = _ref.read(settingsProvider);

    final hasPacmanOrChaotic = state.updates.any((u) =>
        u.source == PackageSource.pacman ||
        u.source == PackageSource.chaoticAur);
    final hasAur = state.updates.any((u) => u.source == PackageSource.aur);
    final hasFlatpak =
        state.updates.any((u) => u.source == PackageSource.flatpak);
    final hasSnap = state.updates.any((u) => u.source == PackageSource.snap);
    final appImageUpdates = state.updates
        .where((u) => u.source == PackageSource.appImage)
        .toList();
    final tarballUpdates = state.updates
        .where((u) => u.source == PackageSource.tarball)
        .toList();

    if (hasPacmanOrChaotic) {
      final code = await pacmanAur.upgradeSystem();
      if (code != 0) {
        state = state.copyWith(isUpdating: false);
        return;
      }
    }

    if (hasAur) {
      await pacmanAur.upgradeAur(settings.aurHelper);
    }

    if (hasFlatpak) {
      await flatpak.updateAll();
    }

    if (hasSnap) {
      await snap.updateAll();
    }

    for (final item in appImageUpdates) {
      await appImage.updateFromGitHub(item);
    }

    for (final item in tarballUpdates) {
      await tarball.updateFromGitHub(item);
    }

    state = state.copyWith(isUpdating: false);
    await checkAll();
  }
}

final updatesProvider =
    StateNotifierProvider<UpdatesNotifier, UpdatesState>((ref) {
  return UpdatesNotifier(ref);
});
