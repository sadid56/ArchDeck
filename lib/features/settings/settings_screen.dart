import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/services/settings_service.dart';
import '../../core/services/shell_service.dart';
import '../../core/theme/app_theme.dart';
import '../pacman_aur/pacman_aur_service.dart';

class SettingsScreen extends ConsumerStatefulWidget {
  const SettingsScreen({super.key});

  @override
  ConsumerState<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends ConsumerState<SettingsScreen> {
  bool? _hasParu;
  bool? _hasYay;
  bool? _hasFlatpak;
  bool? _hasSnap;
  bool? _hasChaoticAur;
  bool _isSettingUpChaotic = false;

  @override
  void initState() {
    super.initState();
    _detectBinaries();
  }

  Future<void> _detectBinaries() async {
    final shell = ref.read(shellServiceProvider.notifier);
    final pacmanAur = ref.read(pacmanAurServiceProvider);
    final results = await Future.wait([
      shell.commandExists('paru'),
      shell.commandExists('yay'),
      shell.commandExists('flatpak'),
      shell.commandExists('snap'),
      pacmanAur.isChaoticAurEnabled(),
    ]);
    if (!mounted) return;
    setState(() {
      _hasParu = results[0];
      _hasYay = results[1];
      _hasFlatpak = results[2];
      _hasSnap = results[3];
      _hasChaoticAur = results[4];
    });
  }

  Future<void> _enableChaoticAur() async {
    setState(() => _isSettingUpChaotic = true);
    final code = await ref.read(pacmanAurServiceProvider).setupChaoticAur();
    await _detectBinaries();
    if (!mounted) return;
    setState(() => _isSettingUpChaotic = false);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          code == 0
              ? 'Chaotic-AUR repository enabled!'
              : 'Chaotic-AUR setup failed. Check console output.',
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final settings = ref.watch(settingsProvider);
    final notifier = ref.read(settingsProvider.notifier);
    final scheme = Theme.of(context).colorScheme;

    return Align(
      alignment: Alignment.topLeft,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 820),
        child: ListView(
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
                    subtitle: 'Runs as regular user without pkexec.',
                    trailing: SegmentedButton<AurHelper>(
                      showSelectedIcon: false,
                      segments: const [
                        ButtonSegment(
                          value: AurHelper.paru,
                          label: Text('paru', softWrap: false, maxLines: 1),
                        ),
                        ButtonSegment(
                          value: AurHelper.yay,
                          label: Text('yay', softWrap: false, maxLines: 1),
                        ),
                      ],
                      selected: {settings.aurHelper},
                      onSelectionChanged: (val) =>
                          notifier.setAurHelper(val.first),
                    ),
                  ),
                  const Divider(),
                  _BackendRow(
                    icon: Icons.terminal_rounded,
                    name: 'paru',
                    available: _hasParu,
                  ),
                  const Divider(),
                  _BackendRow(
                    icon: Icons.terminal_rounded,
                    name: 'yay',
                    available: _hasYay,
                  ),
                  const Divider(),
                  _BackendRow(
                    icon: Icons.layers_outlined,
                    name: 'Flatpak',
                    available: _hasFlatpak,
                  ),
                  const Divider(),
                  _BackendRow(
                    icon: Icons.widgets_outlined,
                    name: 'Snap',
                    available: _hasSnap,
                  ),
                  const Divider(),
                  _BackendRow(
                    icon: Icons.bolt_rounded,
                    name: 'Chaotic-AUR',
                    available: _hasChaoticAur,
                    action: _hasChaoticAur == false
                        ? FilledButton.tonal(
                            onPressed:
                                _isSettingUpChaotic ? null : _enableChaoticAur,
                            child: Text(
                              _isSettingUpChaotic ? 'Enabling...' : 'Enable',
                            ),
                          )
                        : null,
                  ),
                ],
              ),
            ),

            const SizedBox(height: 22),
            const _SectionLabel('Local Integration'),
            const SizedBox(height: 8),
            Card(
              child: Column(
                children: [
                  _SettingRow(
                    icon: Icons.folder_outlined,
                    title: 'Applications Directory',
                    subtitle: settings.appImageDir,
                    trailing: FilledButton.tonal(
                      onPressed: () async {
                        final dir = await FilePicker.platform.getDirectoryPath(
                          initialDirectory: settings.appImageDir,
                        );
                        if (dir != null) {
                          await notifier.setAppImageDir(dir);
                        }
                      },
                      child: const Text('Browse'),
                    ),
                  ),
                  const Divider(),
                  _SettingRow(
                    icon: Icons.link_rounded,
                    title: 'Symlink Tarball binaries to ~/.local/bin',
                    subtitle: 'Launch extracted tarball apps from terminal.',
                    trailing: Switch(
                      value: settings.createBinSymlink,
                      onChanged: notifier.setCreateBinSymlink,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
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
    required this.subtitle,
    required this.trailing,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final Widget trailing;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
      child: Row(
        children: [
          Icon(icon, size: 20, color: scheme.onSurfaceVariant),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: Theme.of(context)
                      .textTheme
                      .bodyMedium
                      ?.copyWith(fontWeight: FontWeight.w500),
                ),
                const SizedBox(height: 2),
                Text(
                  subtitle,
                  style: Theme.of(context)
                      .textTheme
                      .bodySmall
                      ?.copyWith(color: scheme.onSurfaceVariant),
                ),
              ],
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
