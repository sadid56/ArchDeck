import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/models/package_item.dart';
import '../../core/services/desktop_integration_service.dart';
import '../../core/services/self_update_service.dart';
import '../../core/services/settings_service.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/app_toast.dart';
import '../../shared/widgets/app_button.dart';
import '../explore/package_repository.dart';
import '../firmware/firmware_service.dart';
import '../kde_widgets/kde_widgets_service.dart';
import '../pacman_aur/pacman_aur_service.dart';

class SettingsScreen extends ConsumerStatefulWidget {
  const SettingsScreen({super.key});

  @override
  ConsumerState<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends ConsumerState<SettingsScreen> {
  bool? _hasFirmware;
  bool? _hasKdeWidgets;
  bool _isSettingUpChaotic = false;
  bool _isCheckingFirmware = false;
  bool _isUpdatingFirmware = false;
  List<UpdateItem> _firmwareUpdates = [];
  bool _hasCheckedFirmware = false;

  @override
  void initState() {
    super.initState();
    _detectExtras();
  }

  Future<void> _detectExtras() async {
    final firmware = ref.read(firmwareServiceProvider);
    final kdeWidgets = ref.read(kdeWidgetsServiceProvider);
    final results = await Future.wait([
      firmware.isAvailable(),
      kdeWidgets.isAvailable(),
    ]);
    if (!mounted) return;
    setState(() {
      _hasFirmware = results[0];
      _hasKdeWidgets = results[1];
    });
    if (results[0]) {
      await _checkFirmwareUpdates();
    }
  }

  Future<void> _checkFirmwareUpdates() async {
    setState(() => _isCheckingFirmware = true);
    final updates = await ref.read(firmwareServiceProvider).checkUpdates();
    if (!mounted) return;
    setState(() {
      _firmwareUpdates = updates;
      _isCheckingFirmware = false;
      _hasCheckedFirmware = true;
    });
  }

  Future<void> _updateFirmware() async {
    setState(() => _isUpdatingFirmware = true);
    final code = await ref.read(firmwareServiceProvider).updateAll();
    if (!mounted) return;
    setState(() => _isUpdatingFirmware = false);
    showAppToast(
      context,
      code == 0
          ? 'Firmware updated successfully!'
          : 'Firmware update failed. Check console output.',
    );
    await _checkFirmwareUpdates();
  }

  Future<void> _enableChaoticAur() async {
    setState(() => _isSettingUpChaotic = true);
    final code = await ref.read(pacmanAurServiceProvider).setupChaoticAur();
    ref.invalidate(availableBackendsProvider);
    if (!mounted) return;
    setState(() => _isSettingUpChaotic = false);
    showAppToast(
      context,
      code == 0
          ? 'Chaotic-AUR repository enabled!'
          : 'Chaotic-AUR setup failed. Check console output.',
    );
  }

  @override
  Widget build(BuildContext context) {
    final settings = ref.watch(settingsProvider);
    final notifier = ref.read(settingsProvider.notifier);
    final selfUpdate = ref.watch(selfUpdateProvider);
    final selfUpdateNotifier = ref.read(selfUpdateProvider.notifier);
    final backends = ref.watch(availableBackendsProvider).valueOrNull;
    final hasParu = backends?.hasParu;
    final hasYay = backends?.hasYay;
    final hasFlatpak = backends?.hasFlatpak;
    final hasSnap = backends?.hasSnap;
    final hasChaoticAur = backends?.hasChaoticAur;
    final scheme = Theme.of(context).colorScheme;

    return ListView(
          padding: const EdgeInsets.fromLTRB(28, 22, 28, 24),
          children: [
            Text(
              'Settings',
              style: Theme.of(context)
                  .textTheme
                  .headlineSmall
                  ?.copyWith(fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 20),

            const _SectionLabel('Appearance'),
            const SizedBox(height: 8),
            Card(
              child: Column(
                children: [
                  _SettingRow(
                    icon: Icons.contrast_rounded,
                    title: 'Theme Mode',
                    subtitle: 'Dark, light, or follow system theme.',
                    trailing: SegmentedButton<ThemeMode>(
                      showSelectedIcon: false,
                      segments: const [
                        ButtonSegment(
                          value: ThemeMode.dark,
                          icon: Icon(Icons.dark_mode_rounded, size: 16),
                          label: Text('Dark', softWrap: false, maxLines: 1),
                        ),
                        ButtonSegment(
                          value: ThemeMode.light,
                          icon: Icon(Icons.light_mode_rounded, size: 16),
                          label: Text('Light', softWrap: false, maxLines: 1),
                        ),
                        ButtonSegment(
                          value: ThemeMode.system,
                          icon: Icon(Icons.brightness_auto_rounded, size: 16),
                          label: Text('Auto', softWrap: false, maxLines: 1),
                        ),
                      ],
                      selected: {settings.themeMode},
                      onSelectionChanged: (val) =>
                          notifier.setThemeMode(val.first),
                    ),
                  ),
                  const Divider(),
                  _SettingRow(
                    icon: Icons.palette_outlined,
                    title: 'Accent Color',
                    subtitle: 'Material You dynamic seed color.',
                    trailing: Wrap(
                      spacing: 8,
                      children: AppTheme.presets.map((preset) {
                        final isSelected =
                            settings.seedColorValue == preset.color.toARGB32();
                        return Tooltip(
                          message: preset.name,
                          child: InkWell(
                            borderRadius: BorderRadius.circular(18),
                            onTap: () => notifier.setSeedColor(preset.color),
                            child: Container(
                              width: 26,
                              height: 26,
                              decoration: BoxDecoration(
                                color: preset.color,
                                shape: BoxShape.circle,
                                border: isSelected
                                    ? Border.all(
                                        color: scheme.onSurface,
                                        width: 2,
                                      )
                                    : null,
                              ),
                              child: isSelected
                                  ? const Icon(
                                      Icons.check_rounded,
                                      size: 14,
                                      color: Colors.white,
                                    )
                                  : null,
                            ),
                          ),
                        );
                      }).toList(),
                    ),
                  ),
                ],
              ),
            ),

            const SizedBox(height: 22),
            const _SectionLabel('Package Backends'),
            const SizedBox(height: 8),
            Card(
              child: Column(
                children: [
                  _SettingRow(
                    icon: Icons.build_circle_outlined,
                    title: 'Preferred AUR Helper',
                    trailing: SegmentedButton<AurHelper>(
                      showSelectedIcon: false,
                      segments: [
                        ButtonSegment(
                          value: AurHelper.paru,
                          enabled: hasParu != false || hasYay == false,
                          label: const Text('paru', softWrap: false, maxLines: 1),
                        ),
                        ButtonSegment(
                          value: AurHelper.yay,
                          enabled: hasYay != false || hasParu == false,
                          label: const Text('yay', softWrap: false, maxLines: 1),
                        ),
                      ],
                      selected: {settings.aurHelper},
                      onSelectionChanged: (val) =>
                          notifier.setAurHelper(val.first),
                    ),
                  ),
                  if ((hasParu == true && hasYay == true) ||
                      (hasParu == true && hasYay == false) ||
                      (hasParu == false && hasYay == true)) ...[
                    const Divider(),
                    Padding(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 16, vertical: 10),
                      child: Row(
                        children: [
                          Icon(
                            hasParu == true && hasYay == true
                                ? Icons.shield_outlined
                                : Icons.info_outline_rounded,
                            size: 17,
                            color: scheme.primary,
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Text(
                              hasParu == true && hasYay == true
                                  ? 'Both paru & yay detected — locked to ${settings.aurHelper.name} to avoid conflicts'
                                  : hasParu == true
                                      ? 'paru is already installed (yay not found)'
                                      : 'yay is already installed (paru not found)',
                              style: Theme.of(context)
                                  .textTheme
                                  .bodySmall
                                  ?.copyWith(color: scheme.onSurfaceVariant),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                  const Divider(),
                  _BackendRow(
                    icon: Icons.terminal_rounded,
                    name: 'paru',
                    available: hasParu,
                  ),
                  const Divider(),
                  _BackendRow(
                    icon: Icons.terminal_rounded,
                    name: 'yay',
                    available: hasYay,
                  ),
                  const Divider(),
                  _BackendRow(
                    icon: Icons.layers_outlined,
                    name: 'Flatpak',
                    available: hasFlatpak,
                  ),
                  const Divider(),
                  _BackendRow(
                    icon: Icons.widgets_outlined,
                    name: 'Snap',
                    available: hasSnap,
                  ),
                  const Divider(),
                  _BackendRow(
                    icon: Icons.memory_rounded,
                    name: 'Firmware (fwupdmgr)',
                    available: _hasFirmware,
                  ),
                  const Divider(),
                  _BackendRow(
                    icon: Icons.extension_outlined,
                    name: 'KDE Widgets (kpackagetool)',
                    available: _hasKdeWidgets,
                  ),
                  const Divider(),
                  _BackendRow(
                    icon: Icons.bolt_rounded,
                    name: 'Chaotic-AUR',
                    available: hasChaoticAur,
                    action: hasChaoticAur == false
                        ? AppButton(
                            label:
                                _isSettingUpChaotic ? 'Enabling...' : 'Enable',
                            variant: AppButtonVariant.tonal,
                            isLoading: _isSettingUpChaotic,
                            onPressed: _enableChaoticAur,
                          )
                        : null,
                  ),
                ],
              ),
            ),

            const SizedBox(height: 22),
            const _SectionLabel('System & Background'),
            const SizedBox(height: 8),
            Card(
              child: Column(
                children: [
                  _SettingRow(
                    icon: Icons.dock_rounded,
                    title: 'System Tray Icon',
                    subtitle: 'Show PkgBay in the KDE Plasma system tray.',
                    trailing: Switch(
                      value: settings.systemTrayEnabled,
                      onChanged: notifier.setSystemTrayEnabled,
                    ),
                  ),
                  const Divider(),
                  _SettingRow(
                    icon: Icons.sync_rounded,
                    title: 'Run in Background',
                    subtitle:
                        'Minimize to tray on close and check updates periodically.',
                    trailing: Switch(
                      value: settings.runInBackground,
                      onChanged: (val) async {
                        await notifier.setRunInBackground(val);
                        if (settings.autoStart) {
                          await DesktopIntegrationService.syncAutostart(
                            enabled: true,
                            minimized: val,
                          );
                        }
                      },
                    ),
                  ),
                  if (settings.runInBackground) ...[
                    const Divider(),
                    _SettingRow(
                      icon: Icons.schedule_rounded,
                      title: 'Background Check Interval',
                      subtitle: 'How often to check for new updates.',
                      trailing: SegmentedButton<int>(
                        showSelectedIcon: false,
                        segments: const [
                          ButtonSegment(
                            value: 30,
                            label: Text('30m', softWrap: false, maxLines: 1),
                          ),
                          ButtonSegment(
                            value: 60,
                            label: Text('1h', softWrap: false, maxLines: 1),
                          ),
                          ButtonSegment(
                            value: 360,
                            label: Text('6h', softWrap: false, maxLines: 1),
                          ),
                        ],
                        selected: {settings.checkIntervalMinutes},
                        onSelectionChanged: (val) =>
                            notifier.setCheckIntervalMinutes(val.first),
                      ),
                    ),
                  ],
                  const Divider(),
                  _SettingRow(
                    icon: Icons.notifications_active_outlined,
                    title: 'Update Notifications',
                    subtitle:
                        'Send a desktop notification when updates arrive.',
                    trailing: Switch(
                      value: settings.updateNotifications,
                      onChanged: notifier.setUpdateNotifications,
                    ),
                  ),
                  const Divider(),
                  _SettingRow(
                    icon: Icons.power_settings_new_rounded,
                    title: 'Start on Login (Autostart)',
                    subtitle:
                        'Creates ~/.config/autostart/pkgbay.desktop on Arch/KDE.',
                    trailing: Switch(
                      value: settings.autoStart,
                      onChanged: (val) async {
                        await notifier.setAutoStart(val);
                        await DesktopIntegrationService.syncAutostart(
                          enabled: val,
                          minimized: settings.runInBackground,
                        );
                      },
                    ),
                  ),
                ],
              ),
            ),

            const SizedBox(height: 22),
            const _SectionLabel('Firmware'),
            const SizedBox(height: 8),
            Card(
              child: Padding(
                padding:
                    const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                child: Row(
                  children: [
                    Icon(
                      Icons.memory_rounded,
                      size: 20,
                      color: _firmwareUpdates.isNotEmpty
                          ? scheme.primary
                          : scheme.onSurfaceVariant,
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Text(
                        _hasFirmware == false
                            ? 'fwupdmgr not installed'
                            : _isCheckingFirmware
                                ? 'Checking firmware updates...'
                                : !_hasCheckedFirmware
                                    ? 'Firmware status not checked'
                                    : _firmwareUpdates.isEmpty
                                        ? 'System firmware is up to date'
                                        : '${_firmwareUpdates.length} firmware ${_firmwareUpdates.length == 1 ? 'update' : 'updates'} available (${_firmwareUpdates.map((e) => '${e.name} ${e.currentVersion} → ${e.newVersion}').join(', ')})',
                        style: Theme.of(context)
                            .textTheme
                            .bodyMedium
                            ?.copyWith(fontWeight: FontWeight.w500),
                      ),
                    ),
                    const SizedBox(width: 12),
                    if (_hasFirmware == true) ...[
                      AppButton(
                        label: 'Check',
                        variant: AppButtonVariant.tonal,
                        isLoading: _isCheckingFirmware,
                        onPressed:
                            _isUpdatingFirmware ? null : _checkFirmwareUpdates,
                      ),
                      if (_firmwareUpdates.isNotEmpty) ...[
                        const SizedBox(width: 8),
                        AppButton(
                          label: 'Update',
                          icon: Icons.system_update_alt_rounded,
                          isLoading: _isUpdatingFirmware,
                          onPressed: _updateFirmware,
                        ),
                      ],
                    ],
                  ],
                ),
              ),
            ),

            const SizedBox(height: 22),
            const _SectionLabel('About & App Updates'),
            const SizedBox(height: 8),
            Card(
              child: Column(
                children: [
                  _SettingRow(
                    icon: Icons.rocket_launch_outlined,
                    title: 'ArchDeck v${SelfUpdateNotifier.currentVersion}',
                    subtitle: selfUpdate.availableUpdate != null
                        ? 'Update available: ${selfUpdate.availableUpdate!.tagName}'
                        : 'Check GitHub Releases for newer ArchDeck versions.',
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        AppButton(
                          label: 'Check',
                          variant: AppButtonVariant.tonal,
                          isLoading: selfUpdate.isChecking,
                          onPressed: selfUpdate.isUpdating
                              ? null
                              : () async {
                                  final info = await selfUpdateNotifier
                                      .checkForUpdate();
                                  if (!mounted) return;
                                  showAppToast(
                                    context,
                                    info != null
                                        ? 'ArchDeck ${info.tagName} available!'
                                        : 'ArchDeck is up to date.',
                                  );
                                },
                        ),
                        if (selfUpdate.availableUpdate != null) ...[
                          const SizedBox(width: 8),
                          AppButton(
                            label: 'Update',
                            icon: Icons.system_update_alt_rounded,
                            isLoading: selfUpdate.isUpdating,
                            onPressed: () async {
                              final ok =
                                  await selfUpdateNotifier.applyUpdate();
                              if (!ok && mounted) {
                                showAppToast(
                                  context,
                                  ref.read(selfUpdateProvider).error ??
                                      'Self-update failed.',
                                );
                              }
                            },
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ],
    );
  }
}

class _SectionLabel extends StatelessWidget {
  const _SectionLabel(this.text);
  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(left: 4),
      child: Text(
        text,
        style: Theme.of(context).textTheme.titleSmall?.copyWith(
              color: Theme.of(context).colorScheme.primary,
              fontWeight: FontWeight.w600,
            ),
      ),
    );
  }
}

class _SettingRow extends StatelessWidget {
  const _SettingRow({
    required this.icon,
    required this.title,
    String? subtitle,
    required this.trailing,
  });

  final IconData icon;
  final String title;
  final Widget trailing;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: Row(
        children: [
          Icon(icon, size: 20, color: scheme.onSurfaceVariant),
          const SizedBox(width: 14),
          Expanded(
            child: Text(
              title,
              style: Theme.of(context)
                  .textTheme
                  .bodyMedium
                  ?.copyWith(fontWeight: FontWeight.w500),
            ),
          ),
          const SizedBox(width: 16),
          trailing,
        ],
      ),
    );
  }
}

class _BackendRow extends StatelessWidget {
  const _BackendRow({
    required this.icon,
    required this.name,
    required this.available,
    this.action,
  });

  final IconData icon;
  final String name;
  final bool? available;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final isReady = available == true;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 11),
      child: Row(
        children: [
          Icon(
            icon,
            size: 19,
            color: isReady ? scheme.primary : scheme.onSurfaceVariant,
          ),
          const SizedBox(width: 14),
          Text(
            name,
            style: Theme.of(context)
                .textTheme
                .bodyMedium
                ?.copyWith(fontWeight: FontWeight.w500),
          ),
          const Spacer(),
          if (action != null) ...[
            action!,
            const SizedBox(width: 10),
          ],
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            decoration: BoxDecoration(
              color: isReady
                  ? scheme.primaryContainer
                  : scheme.surfaceContainerHigh,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Text(
              available == null
                  ? 'Checking'
                  : isReady
                      ? 'Available'
                      : 'Not installed',
              style: Theme.of(context).textTheme.labelSmall?.copyWith(
                    color: isReady
                        ? scheme.onPrimaryContainer
                        : scheme.onSurfaceVariant,
                    fontWeight: FontWeight.w600,
                  ),
            ),
          ),
        ],
      ),
    );
  }
}
