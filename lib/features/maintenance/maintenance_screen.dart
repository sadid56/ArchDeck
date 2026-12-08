import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/services/shell_service.dart';
import '../../core/utils/app_toast.dart';
import '../../shared/widgets/app_button.dart';
import '../../shared/widgets/source_filter_dropdown.dart';
import 'arch_maintenance_service.dart';

class MaintenanceScreen extends ConsumerStatefulWidget {
  const MaintenanceScreen({super.key});

  @override
  ConsumerState<MaintenanceScreen> createState() => _MaintenanceScreenState();
}

class _MaintenanceScreenState extends ConsumerState<MaintenanceScreen> {
  bool _isScanning = false;

  List<ArchNewsItem> _archNews = [];
  KernelHealth? _kernelHealth;
  List<DiskUsageItem> _disks = [];
  List<SystemHealthCheckItem> _healthChecks = [];
  bool _pacmanLocked = false;
  bool _pacmanRunning = false;
  List<String> _pacnewFiles = [];

  List<String> _pacmanOrphans = [];
  bool _isCleaningPacmanOrphans = false;

  List<String> _flatpakUnused = [];
  bool _isCleaningFlatpak = false;

  List<SnapRevisionItem> _snapOld = [];
  bool _isCleaningSnap = false;

  CacheStatus? _cacheStatus;
  bool _isCleaningCache = false;

  MirrorStatus? _mirrorStatus;
  List<MirrorTestResult> _mirrorTests = [];
  bool _isTestingMirrors = false;
  bool _isRefreshingMirrors = false;
  bool _didAutoTestMirrors = false;
  String? _mirrorCountry = 'Bangladesh';

  @override
  void initState() {
    super.initState();
    _scanAll();
  }

  Future<void> _scanAll() async {
    setState(() => _isScanning = true);
    final maint = ref.read(archMaintenanceServiceProvider);
    final results = await Future.wait([
      maint.listOrphans(),
      maint.listFlatpakUnused(),
      maint.listSnapOldRevisions(),
      maint.inspectCache(),
      maint.inspectMirrorlist(),
      maint.fetchArchNews(limit: 4),
      maint.checkKernel(),
      maint.checkDiskUsage(),
      maint.runSystemHealthChecks(),
      maint.checkPacmanLock(),
      maint.listPacnewFiles(),
    ]);
    if (!mounted) return;
    final lockStatus = results[9] as ({bool locked, bool processRunning});
    setState(() {
      _pacmanOrphans = results[0] as List<String>;
      _flatpakUnused = results[1] as List<String>;
      _snapOld = results[2] as List<SnapRevisionItem>;
      _cacheStatus = results[3] as CacheStatus;
      _mirrorStatus = results[4] as MirrorStatus;
      _archNews = results[5] as List<ArchNewsItem>;
      _kernelHealth = results[6] as KernelHealth?;
      _disks = results[7] as List<DiskUsageItem>;
      _healthChecks = results[8] as List<SystemHealthCheckItem>;
      _pacmanLocked = lockStatus.locked;
      _pacmanRunning = lockStatus.processRunning;
      _pacnewFiles = results[10] as List<String>;
      _isScanning = false;
    });
    if (!_didAutoTestMirrors &&
        (_mirrorStatus?.activeUrls.isNotEmpty ?? false)) {
      _didAutoTestMirrors = true;
      unawaited(_testMirrors());
    }
  }

  Future<void> _unlockPacman() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Remove stale pacman lock?'),
        content: const Text(
          'Only remove /var/lib/pacman/db.lck if no pacman or AUR update is currently running.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancel'),
          ),
          AppButton(
            label: 'Unlock',
            variant: AppButtonVariant.destructive,
            onPressed: () => Navigator.of(ctx).pop(true),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    await ref.read(archMaintenanceServiceProvider).removePacmanLock();
    await _scanAll();
  }

  Future<void> _showPacnewDiff(String pacnewPath) async {
    final diff =
        await ref.read(archMaintenanceServiceProvider).diffPacnew(pacnewPath);
    if (!mounted) return;
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(pacnewPath),
        content: SizedBox(
          width: 680,
          height: 420,
          child: Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: const Color(0xFF0D1117),
              borderRadius: BorderRadius.circular(10),
            ),
            child: SingleChildScrollView(
              child: SelectableText(
                diff,
                style: GoogleFonts.jetBrainsMono(
                  fontSize: 12,
                  color: const Color(0xFFE6EDF3),
                ),
              ),
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Close'),
          ),
        ],
      ),
    );
  }

  Future<void> _applyPacnew(String pacnewPath) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Overwrite with .pacnew?'),
        content: Text(
          'This will replace the current config with $pacnewPath.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancel'),
          ),
          AppButton(
            label: 'Use New',
            onPressed: () => Navigator.of(ctx).pop(true),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    await ref.read(archMaintenanceServiceProvider).applyPacnew(pacnewPath);
    await _scanAll();
  }

  Future<void> _removePacnew(String pacnewPath) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Keep current config?'),
        content: Text('This will delete $pacnewPath.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancel'),
          ),
          AppButton(
            label: 'Keep Current',
            variant: AppButtonVariant.tonal,
            onPressed: () => Navigator.of(ctx).pop(true),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    await ref.read(archMaintenanceServiceProvider).removePacnew(pacnewPath);
    await _scanAll();
  }

  Future<void> _cleanPacmanOrphans() async {
    if (_pacmanOrphans.isEmpty) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Remove ${_pacmanOrphans.length} orphan packages?'),
        content: Text(
          _pacmanOrphans.take(12).join(', ') +
              (_pacmanOrphans.length > 12
                  ? ' and ${_pacmanOrphans.length - 12} more'
                  : ''),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancel'),
          ),
          AppButton(
            label: 'Remove',
            variant: AppButtonVariant.destructive,
            onPressed: () => Navigator.of(ctx).pop(true),
          ),
        ],
      ),
    );
    if (confirmed != true) return;

    setState(() => _isCleaningPacmanOrphans = true);
    await ref
        .read(archMaintenanceServiceProvider)
        .removeOrphans(_pacmanOrphans);
    if (!mounted) return;
    setState(() => _isCleaningPacmanOrphans = false);
    await _scanAll();
  }

  Future<void> _cleanFlatpakUnused() async {
    setState(() => _isCleaningFlatpak = true);
    await ref.read(archMaintenanceServiceProvider).cleanFlatpakUnused();
    if (!mounted) return;
    setState(() => _isCleaningFlatpak = false);
    await _scanAll();
  }

  Future<void> _cleanSnapOld() async {
    setState(() => _isCleaningSnap = true);
    await ref
        .read(archMaintenanceServiceProvider)
        .cleanSnapOldRevisions(_snapOld);
    if (!mounted) return;
    setState(() => _isCleaningSnap = false);
    await _scanAll();
  }

  Future<void> _cleanCache() async {
    final keep = await showDialog<int>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Clean Pacman Cache'),
        content: const Text(
          'Choose whether to remove all cached package files or keep the latest version of each installed package.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Cancel'),
          ),
          OutlinedButton(
            onPressed: () => Navigator.of(ctx).pop(1),
            child: const Text('Keep Latest (1)'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(0),
            child: const Text('Clean All'),
          ),
        ],
      ),
    );
    if (keep == null) return;

    setState(() => _isCleaningCache = true);
    final code = await ref
        .read(archMaintenanceServiceProvider)
        .cleanCache(keepVersions: keep);
    if (!mounted) return;
    setState(() => _isCleaningCache = false);
    if (code == 0) {
      showAppToast(context, 'Pacman cache cleaned!');
    }
    await _scanAll();
  }

  Future<void> _testMirrors() async {
    final urls = _mirrorStatus?.activeUrls ?? [];
    if (urls.isEmpty) return;
    setState(() => _isTestingMirrors = true);
    final results =
        await ref.read(archMaintenanceServiceProvider).testMirrors(urls);
    if (!mounted) return;
    setState(() {
      _mirrorTests = results;
      _isTestingMirrors = false;
    });
  }

  Future<void> _refreshMirrors() async {
    setState(() => _isRefreshingMirrors = true);
    final code = await ref
        .read(archMaintenanceServiceProvider)
        .refreshMirrors(country: _mirrorCountry);
    if (!mounted) return;
    setState(() => _isRefreshingMirrors = false);
    showAppToast(
      context,
      code == 0
          ? 'Mirrorlist updated with fastest mirrors!'
          : 'Mirror refresh failed. Check console output.',
    );
    await _scanAll();
  }

  @override
  Widget build(BuildContext context) {
    final isBusy = ref.watch(shellServiceProvider.select((s) => s.isRunning));
    final scheme = Theme.of(context).colorScheme;

    return ListView(
          padding: const EdgeInsets.fromLTRB(28, 22, 28, 24),
          children: [
            Row(
              children: [
                Text(
                  'Maintenance',
                  style: Theme.of(context)
                      .textTheme
                      .headlineSmall
                      ?.copyWith(fontWeight: FontWeight.w700),
                ),
                const Spacer(),
                AppButton(
                  label: 'Scan All',
                  icon: Icons.refresh_rounded,
                  variant: AppButtonVariant.tonal,
                  isPill: true,
                  isLoading: _isScanning,
                  onPressed: isBusy ? null : _scanAll,
                ),
              ],
            ),
            // Pacman Lock Indicator (shown when /var/lib/pacman/db.lck exists)
            if (_pacmanLocked) ...[
              const SizedBox(height: 22),
              Card(
                color: _pacmanRunning
                    ? scheme.secondaryContainer
                    : scheme.errorContainer,
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                      horizontal: 16, vertical: 13),
                  child: Row(
                    children: [
                      Icon(
                        _pacmanRunning
                            ? Icons.lock_clock_outlined
                            : Icons.lock_open_rounded,
                        size: 20,
                        color: _pacmanRunning
                            ? scheme.onSecondaryContainer
                            : scheme.onErrorContainer,
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Text(
                          _pacmanRunning
                              ? 'Pacman lock active (/var/lib/pacman/db.lck) — pacman is running'
                              : 'Stale pacman lock detected (/var/lib/pacman/db.lck)',
                          style:
                              Theme.of(context).textTheme.bodyMedium?.copyWith(
                                    fontWeight: FontWeight.w600,
                                    color: _pacmanRunning
                                        ? scheme.onSecondaryContainer
                                        : scheme.onErrorContainer,
                                  ),
                        ),
                      ),
                      if (!_pacmanRunning)
                        AppButton(
                          label: 'Unlock',
                          variant: AppButtonVariant.destructive,
                          onPressed: isBusy ? null : _unlockPacman,
                        ),
                    ],
                  ),
                ),
              ),
            ],

            // 1. Kernel & System Health (sysup)
            if (_kernelHealth != null || _healthChecks.isNotEmpty) ...[
              const SizedBox(height: 22),
              const _SectionLabel('System & Kernel Health'),
              const SizedBox(height: 8),
              Card(
                child: Column(
                  children: [
                    if (_kernelHealth != null)
                      _HealthRow(
                        icon: Icons.memory_rounded,
                        label: 'Running Kernel',
                        summary: _kernelHealth!.modulesPresent
                            ? '${_kernelHealth!.runningKernel}${_kernelHealth!.installedPackage != null ? ' (${_kernelHealth!.installedPackage})' : ''}'
                            : '${_kernelHealth!.runningKernel} · Modules missing (reboot recommended)',
                        level: _kernelHealth!.modulesPresent
                            ? HealthLevel.ok
                            : HealthLevel.warn,
                      ),
                    for (var i = 0; i < _healthChecks.length; i++) ...[
                      if (_kernelHealth != null || i > 0) const Divider(),
                      _HealthRow(
                        icon: _iconForHealth(_healthChecks[i].label),
                        label: _healthChecks[i].label,
                        summary: _healthChecks[i].summary,
                        level: _healthChecks[i].level,
                        details: _healthChecks[i].details,
                      ),
                    ],
                  ],
                ),
              ),
            ],

            // .pacnew / .pacsave Merge System
            if (_pacnewFiles.isNotEmpty) ...[
              const SizedBox(height: 22),
              const _SectionLabel('Config Files (.pacnew Merge)'),
              const SizedBox(height: 8),
              Card(
                child: Column(
                  children: [
                    for (var i = 0; i < _pacnewFiles.length; i++) ...[
                      if (i > 0) const Divider(),
                      Padding(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 16, vertical: 11),
                        child: Row(
                          children: [
                            Icon(Icons.tune_rounded,
                                size: 19, color: Colors.orange),
                            const SizedBox(width: 14),
                            Expanded(
                              child: Text(
                                _pacnewFiles[i],
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: Theme.of(context)
                                    .textTheme
                                    .bodyMedium
                                    ?.copyWith(fontWeight: FontWeight.w500),
                              ),
                            ),
                            const SizedBox(width: 8),
                            AppButton(
                              label: 'Diff',
                              variant: AppButtonVariant.tonal,
                              onPressed: () =>
                                  _showPacnewDiff(_pacnewFiles[i]),
                            ),
                            const SizedBox(width: 6),
                            AppButton(
                              label: 'Use New',
                              variant: AppButtonVariant.tonal,
                              onPressed: isBusy
                                  ? null
                                  : () => _applyPacnew(_pacnewFiles[i]),
                            ),
                            const SizedBox(width: 6),
                            AppButton(
                              label: 'Keep Current',
                              variant: AppButtonVariant.outlined,
                              onPressed: isBusy
                                  ? null
                                  : () => _removePacnew(_pacnewFiles[i]),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],

            // 3. Storage / Disk Check
            if (_disks.isNotEmpty) ...[
              const SizedBox(height: 22),
              const _SectionLabel('Disk Usage'),
              const SizedBox(height: 8),
              Card(
                child: Column(
                  children: [
                    for (var i = 0; i < _disks.length; i++) ...[
                      if (i > 0) const Divider(),
                      _DiskRow(disk: _disks[i]),
                    ],
                  ],
                ),
              ),
            ],

            const SizedBox(height: 22),
            const _SectionLabel('Orphan & Unused Packages'),
            const SizedBox(height: 8),
            Card(
              child: Column(
                children: [
                  _MaintenanceRow(
                    icon: Icons.inventory_2_outlined,
                    title: 'Pacman & AUR Orphans',
                    statusText: _pacmanOrphans.isEmpty
                        ? 'None'
                        : '${_pacmanOrphans.length} found',
                    hasAction: _pacmanOrphans.isNotEmpty,
                    action: _pacmanOrphans.isNotEmpty
                        ? AppButton(
                            label: 'Clean',
                            variant: AppButtonVariant.destructive,
                            isLoading: _isCleaningPacmanOrphans,
                            onPressed: isBusy ? null : _cleanPacmanOrphans,
                          )
                        : null,
                  ),
                  const Divider(),
                  _MaintenanceRow(
                    icon: Icons.layers_outlined,
                    title: 'Flatpak Unused Runtimes',
                    statusText: _flatpakUnused.isEmpty
                        ? 'None'
                        : '${_flatpakUnused.length} unused',
                    hasAction: _flatpakUnused.isNotEmpty,
                    action: _flatpakUnused.isNotEmpty
                        ? AppButton(
                            label: 'Clean',
                            variant: AppButtonVariant.tonal,
                            isLoading: _isCleaningFlatpak,
                            onPressed: isBusy ? null : _cleanFlatpakUnused,
                          )
                        : null,
                  ),
                  const Divider(),
                  _MaintenanceRow(
                    icon: Icons.widgets_outlined,
                    title: 'Snap Old Revisions',
                    statusText:
                        _snapOld.isEmpty ? 'None' : '${_snapOld.length} old',
                    hasAction: _snapOld.isNotEmpty,
                    action: _snapOld.isNotEmpty
                        ? AppButton(
                            label: 'Clean',
                            variant: AppButtonVariant.tonal,
                            isLoading: _isCleaningSnap,
                            onPressed: isBusy ? null : _cleanSnapOld,
                          )
                        : null,
                  ),
                ],
              ),
            ),

            const SizedBox(height: 22),
            const _SectionLabel('Package Cache'),
            const SizedBox(height: 8),
            Card(
              child: _MaintenanceRow(
                icon: Icons.storage_outlined,
                title: 'Pacman Cache',
                statusText: _cacheStatus == null
                    ? 'Checking'
                    : '${_cacheStatus!.formattedSize} · ${_cacheStatus!.fileCount} pkgs',
                hasAction: (_cacheStatus?.fileCount ?? 0) > 0,
                action: (_cacheStatus?.fileCount ?? 0) > 0
                    ? AppButton(
                        label: 'Clean',
                        variant: AppButtonVariant.tonal,
                        isLoading: _isCleaningCache,
                        onPressed: isBusy ? null : _cleanCache,
                      )
                    : null,
              ),
            ),

            const SizedBox(height: 22),
            const _SectionLabel('Mirrors'),
            const SizedBox(height: 8),
            Card(
              child: Column(
                children: [
                  Padding(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 16, vertical: 13),
                    child: Row(
                      children: [
                        Icon(Icons.dns_outlined,
                            size: 20, color: scheme.onSurfaceVariant),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Row(
                            children: [
                              Text(
                                _mirrorStatus == null
                                    ? 'Mirrorlist'
                                    : '${_mirrorStatus!.activeCount} active mirrors',
                                style: Theme.of(context)
                                    .textTheme
                                    .bodyMedium
                                    ?.copyWith(fontWeight: FontWeight.w500),
                              ),
                              if (_mirrorTests.isNotEmpty) ...[
                                const SizedBox(width: 10),
                                Builder(
                                  builder: (context) {
                                    final healthy =
                                        _mirrorTests.where((m) => m.ok).length;
                                    final allOk =
                                        healthy == _mirrorTests.length;
                                    return Container(
                                      padding: const EdgeInsets.symmetric(
                                          horizontal: 8, vertical: 3),
                                      decoration: BoxDecoration(
                                        color: (allOk
                                                ? const Color(0xFF22C55E)
                                                : Colors.orange)
                                            .withValues(alpha: 0.16),
                                        borderRadius: BorderRadius.circular(10),
                                      ),
                                      child: Text(
                                        '$healthy / ${_mirrorTests.length} healthy',
                                        style: Theme.of(context)
                                            .textTheme
                                            .labelSmall
                                            ?.copyWith(
                                              color: allOk
                                                  ? const Color(0xFF22C55E)
                                                  : Colors.orange,
                                              fontWeight: FontWeight.w600,
                                            ),
                                      ),
                                    );
                                  },
                                ),
                              ],
                            ],
                          ),
                        ),
                        if ((_mirrorStatus?.activeUrls.isNotEmpty ??
                            false)) ...[
                          AppButton(
                            label: 'Test Mirrors',
                            variant: AppButtonVariant.tonal,
                            isLoading: _isTestingMirrors,
                            onPressed: _testMirrors,
                          ),
                          const SizedBox(width: 8),
                        ],
                        if (_mirrorStatus?.hasReflector == true) ...[
                          SourceFilterDropdown<String?>(
                            height: 36,
                            value: _mirrorCountry,
                            options: const [
                              SourceFilterOption(
                                value: 'Bangladesh',
                                label: 'Bangladesh',
                              ),
                              SourceFilterOption(
                                value: null,
                                label: 'Global',
                              ),
                            ],
                            onChanged: (val) =>
                                setState(() => _mirrorCountry = val),
                          ),
                          const SizedBox(width: 8),
                          AppButton(
                            label: 'Refresh',
                            icon: Icons.speed_rounded,
                            isLoading: _isRefreshingMirrors,
                            onPressed: isBusy ? null : _refreshMirrors,
                          ),
                        ],
                      ],
                    ),
                  ),
                  if (_mirrorTests.isNotEmpty ||
                      (_mirrorStatus?.activeUrls.isNotEmpty ?? false)) ...[
                    const Divider(),
                    Padding(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 16, vertical: 10),
                      child: Column(
                        children: (_mirrorTests.isNotEmpty
                                ? _mirrorTests
                                : _mirrorStatus!.activeUrls.map((raw) {
                                    final host = Uri.tryParse(raw.replaceAll(
                                                r'$repo', 'core'))
                                            ?.host ??
                                        raw;
                                    return MirrorTestResult(
                                      host: host.isNotEmpty ? host : raw,
                                      latencyMs: null,
                                      ok: true,
                                    );
                                  }).toList())
                            .map(
                              (m) => Padding(
                                padding:
                                    const EdgeInsets.symmetric(vertical: 4),
                                child: Row(
                                  children: [
                                    Icon(
                                      _mirrorTests.isEmpty
                                          ? Icons.circle_outlined
                                          : m.ok
                                              ? Icons
                                                  .check_circle_outline_rounded
                                              : Icons.error_outline_rounded,
                                      size: 16,
                                      color: _mirrorTests.isEmpty
                                          ? scheme.onSurfaceVariant
                                          : m.ok
                                              ? const Color(0xFF22C55E)
                                              : scheme.error,
                                    ),
                                    const SizedBox(width: 10),
                                    Expanded(
                                      child: Text(
                                        m.host,
                                        style: Theme.of(context)
                                            .textTheme
                                            .bodySmall,
                                      ),
                                    ),
                                    if (_mirrorTests.isNotEmpty)
                                      Text(
                                        m.latencyMs != null
                                            ? '${m.latencyMs} ms'
                                            : 'Unreachable',
                                        style: Theme.of(context)
                                            .textTheme
                                            .labelSmall
                                            ?.copyWith(
                                              color: m.ok
                                                  ? const Color(0xFF22C55E)
                                                  : scheme.error,
                                              fontWeight: FontWeight.w600,
                                            ),
                                      ),
                                  ],
                                ),
                              ),
                            )
                            .toList(),
                      ),
                    ),
                  ],
                ],
              ),
            ),

            const SizedBox(height: 22),
            // Arch Linux News (Last 4)
            const _SectionLabel('Arch Linux News'),
            const SizedBox(height: 8),
            Card(
              child: _archNews.isEmpty
                  ? Padding(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 16, vertical: 14),
                      child: Row(
                        children: [
                          Icon(Icons.newspaper_outlined,
                              size: 20, color: scheme.onSurfaceVariant),
                          const SizedBox(width: 14),
                          Text(
                            _isScanning
                                ? 'Loading Arch Linux news...'
                                : 'No Arch news loaded',
                            style: Theme.of(context)
                                .textTheme
                                .bodyMedium
                                ?.copyWith(color: scheme.onSurfaceVariant),
                          ),
                        ],
                      ),
                    )
                  : Column(
                      children: [
                        for (var i = 0; i < _archNews.length; i++) ...[
                          if (i > 0) const Divider(),
                          InkWell(
                            onTap: () => launchUrl(Uri.parse(_archNews[i].link)),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 16, vertical: 12),
                              child: Row(
                                children: [
                                  Icon(Icons.article_outlined,
                                      size: 18, color: scheme.primary),
                                  const SizedBox(width: 14),
                                  Expanded(
                                    child: Text(
                                      _archNews[i].title,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: Theme.of(context)
                                          .textTheme
                                          .bodyMedium
                                          ?.copyWith(
                                              fontWeight: FontWeight.w500),
                                    ),
                                  ),
                                  const SizedBox(width: 12),
                                  Text(
                                    _archNews[i].pubDate,
                                    style: Theme.of(context)
                                        .textTheme
                                        .labelSmall
                                        ?.copyWith(
                                            color: scheme.onSurfaceVariant),
                                  ),
                                  const SizedBox(width: 6),
                                  Icon(Icons.open_in_new_rounded,
                                      size: 14, color: scheme.onSurfaceVariant),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
            ),
          ],
    );
  }

  IconData _iconForHealth(String label) {
    if (label.contains('Storage') || label.contains('Memory')) {
      return Icons.storage_outlined;
    }
    if (label.contains('units')) return Icons.settings_applications_outlined;
    if (label.contains('journal')) return Icons.receipt_long_outlined;
    if (label.contains('database')) return Icons.fact_check_outlined;
    if (label.contains('Config')) return Icons.tune_rounded;
    if (label.contains('Time')) return Icons.schedule_rounded;
    if (label.contains('advisories')) return Icons.security_rounded;
    return Icons.health_and_safety_outlined;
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

class _HealthRow extends StatefulWidget {
  const _HealthRow({
    required this.icon,
    required this.label,
    required this.summary,
    required this.level,
    this.details = const [],
  });

  final IconData icon;
  final String label;
  final String summary;
  final HealthLevel level;
  final List<String> details;

  @override
  State<_HealthRow> createState() => _HealthRowState();
}

class _HealthRowState extends State<_HealthRow> {
  bool _expanded = false;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final (badgeColor, badgeText) = switch (widget.level) {
      HealthLevel.ok => (const Color(0xFF22C55E), 'OK'),
      HealthLevel.warn => (Colors.orange, 'WARN'),
      HealthLevel.alert => (scheme.error, 'ALERT'),
      HealthLevel.info => (scheme.primary, 'INFO'),
      HealthLevel.skip => (scheme.onSurfaceVariant, 'SKIP'),
    };
    final hasDetails = widget.details.isNotEmpty;

    return InkWell(
      onTap: hasDetails ? () => setState(() => _expanded = !_expanded) : null,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 11),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(widget.icon, size: 19, color: scheme.onSurfaceVariant),
                const SizedBox(width: 14),
                SizedBox(
                  width: 165,
                  child: Text(
                    widget.label,
                    style: Theme.of(context)
                        .textTheme
                        .bodyMedium
                        ?.copyWith(fontWeight: FontWeight.w500),
                  ),
                ),
                Expanded(
                  child: Text(
                    widget.summary,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context)
                        .textTheme
                        .bodySmall
                        ?.copyWith(color: scheme.onSurfaceVariant),
                  ),
                ),
                const SizedBox(width: 12),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
                  decoration: BoxDecoration(
                    color: badgeColor.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(
                    badgeText,
                    style: Theme.of(context).textTheme.labelSmall?.copyWith(
                          color: badgeColor,
                          fontWeight: FontWeight.w700,
                        ),
                  ),
                ),
                if (hasDetails) ...[
                  const SizedBox(width: 6),
                  Icon(
                    _expanded
                        ? Icons.expand_less_rounded
                        : Icons.expand_more_rounded,
                    size: 18,
                    color: scheme.onSurfaceVariant,
                  ),
                ],
              ],
            ),
            if (_expanded && hasDetails) ...[
              const SizedBox(height: 8),
              if (widget.label == 'Arch advisories')
                _buildAdvisoriesDetails(context, scheme)
              else
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: scheme.surfaceContainerHigh,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: widget.details
                        .take(12)
                        .map(
                          (d) => SelectableText(
                            d,
                            style: GoogleFonts.jetBrainsMono(
                              fontSize: 11.5,
                              color: scheme.onSurfaceVariant,
                            ),
                          ),
                        )
                        .toList(),
                  ),
                ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildAdvisoriesDetails(BuildContext context, ColorScheme scheme) {
    final advRegex = RegExp(
      r'^(\S+)\s+is affected by\s+(.+?)\.\s*\(([^)]+)\)\.\s*(.+?)!?$',
      caseSensitive: false,
    );

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: widget.details.map((raw) {
          final m = advRegex.firstMatch(raw.trim());
          if (m == null) {
            return Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Text(
                raw,
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
              ),
            );
          }

          final pkg = m.group(1)!;
          final issue = m.group(2)!;
          final cves = m
              .group(3)!
              .split(',')
              .map((e) => e.trim())
              .where((e) => e.isNotEmpty)
              .toList();
          final risk = m.group(4)!.trim();
          final riskLower = risk.toLowerCase();
          final riskColor = riskLower.contains('high') ||
                  riskLower.contains('critical')
              ? scheme.error
              : riskLower.contains('medium')
                  ? Colors.orange
                  : scheme.primary;

          return Container(
            width: double.infinity,
            margin: const EdgeInsets.only(bottom: 8),
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: scheme.surfaceContainerLow,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(
                color: riskColor.withValues(alpha: 0.25),
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Text(
                      pkg,
                      style: Theme.of(context).textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                    ),
                    const SizedBox(width: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 8, vertical: 2),
                      decoration: BoxDecoration(
                        color: riskColor.withValues(alpha: 0.14),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(
                        risk,
                        style: Theme.of(context).textTheme.labelSmall?.copyWith(
                              color: riskColor,
                              fontWeight: FontWeight.w700,
                            ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  issue,
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                ),
                if (cves.isNotEmpty) ...[
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 6,
                    runSpacing: 4,
                    children: [
                      ...cves.take(5).map(
                            (cve) => Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 6, vertical: 2),
                              decoration: BoxDecoration(
                                color: scheme.surfaceContainerHighest,
                                borderRadius: BorderRadius.circular(5),
                              ),
                              child: Text(
                                cve,
                                style: GoogleFonts.jetBrainsMono(
                                  fontSize: 10.5,
                                  color: scheme.onSurfaceVariant,
                                ),
                              ),
                            ),
                          ),
                      if (cves.length > 5)
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 6, vertical: 2),
                          decoration: BoxDecoration(
                            color: scheme.surfaceContainerHighest,
                            borderRadius: BorderRadius.circular(5),
                          ),
                          child: Text(
                            '+${cves.length - 5} more',
                            style: Theme.of(context)
                                .textTheme
                                .labelSmall
                                ?.copyWith(color: scheme.onSurfaceVariant),
                          ),
                        ),
                    ],
                  ),
                ],
              ],
            ),
          );
        }).toList(),
      ),
    );
  }
}

class _DiskRow extends StatelessWidget {
  const _DiskRow({required this.disk});
  final DiskUsageItem disk;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final barColor = switch (disk.level) {
      HealthLevel.alert => scheme.error,
      HealthLevel.warn => Colors.orange,
      _ => scheme.primary,
    };

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: Row(
        children: [
          Icon(Icons.storage_rounded, size: 19, color: scheme.onSurfaceVariant),
          const SizedBox(width: 14),
          SizedBox(
            width: 110,
            child: Text(
              disk.mountPoint,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context)
                  .textTheme
                  .bodyMedium
                  ?.copyWith(fontWeight: FontWeight.w600),
            ),
          ),
          Expanded(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(6),
              child: LinearProgressIndicator(
                value: (disk.usedPercent / 100).clamp(0.0, 1.0),
                minHeight: 7,
                backgroundColor: scheme.surfaceContainerHigh,
                color: barColor,
              ),
            ),
          ),
          const SizedBox(width: 14),
          Text(
            '${disk.usedPercent}% · ${disk.availableGiB.toStringAsFixed(1)} GiB free',
            style: Theme.of(context)
                .textTheme
                .labelMedium
                ?.copyWith(color: scheme.onSurfaceVariant),
          ),
        ],
      ),
    );
  }
}

class _MaintenanceRow extends StatelessWidget {
  const _MaintenanceRow({
    required this.icon,
    required this.title,
    required this.statusText,
    required this.hasAction,
    this.action,
  });

  final IconData icon;
  final String title;
  final String statusText;
  final bool hasAction;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: Row(
        children: [
          Icon(
            icon,
            size: 20,
            color: hasAction ? scheme.primary : scheme.onSurfaceVariant,
          ),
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
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            decoration: BoxDecoration(
              color: hasAction
                  ? scheme.primaryContainer
                  : scheme.surfaceContainerHigh,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Text(
              statusText,
              style: Theme.of(context).textTheme.labelSmall?.copyWith(
                    color: hasAction
                        ? scheme.onPrimaryContainer
                        : scheme.onSurfaceVariant,
                    fontWeight: FontWeight.w600,
                  ),
            ),
          ),
          if (action != null) ...[
            const SizedBox(width: 10),
            action!,
          ],
        ],
      ),
    );
  }
}
