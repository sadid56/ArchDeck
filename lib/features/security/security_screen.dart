import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/services/shell_service.dart';
import '../../core/utils/app_toast.dart';
import '../../shared/widgets/app_button.dart';
import '../../shared/widgets/app_search_field.dart';
import '../../shared/widgets/empty_state_view.dart';
import '../../shared/widgets/source_filter_dropdown.dart';
import 'security_service.dart';

enum _RiskFilter { all, high, medium, low }

class SecurityScreen extends ConsumerStatefulWidget {
  const SecurityScreen({super.key});

  @override
  ConsumerState<SecurityScreen> createState() => _SecurityScreenState();
}

class _SecurityScreenState extends ConsumerState<SecurityScreen> {
  final TextEditingController _searchController = TextEditingController();
  final ScrollController _scrollController = ScrollController();

  SecurityScanResult? _scanResult;
  bool _isLoading = true;
  _RiskFilter _filter = _RiskFilter.all;

  @override
  void initState() {
    super.initState();
    _runScan();
  }

  @override
  void dispose() {
    _searchController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  Future<void> _runScan() async {
    setState(() => _isLoading = true);
    final result = await ref.read(securityServiceProvider).scan();
    if (!mounted) return;
    setState(() {
      _scanResult = result;
      _isLoading = false;
    });
  }

  Future<void> _installArchAudit() async {
    final code = await ref.read(securityServiceProvider).installArchAudit();
    if (!mounted) return;
    if (code == 0) {
      await _runScan();
    }
  }

  Future<void> _upgradeSystem() async {
    final code = await ref.read(securityServiceProvider).upgradeSystem();
    if (!mounted) return;
    if (code == 0) {
      await _runScan();
    }
  }

  List<SecurityAdvisory> get _filteredAdvisories {
    final list = _scanResult?.advisories ?? const <SecurityAdvisory>[];
    final q = _searchController.text.trim().toLowerCase();

    return list.where((a) {
      switch (_filter) {
        case _RiskFilter.high:
          if (a.risk != AdvisoryRisk.critical && a.risk != AdvisoryRisk.high) {
            return false;
          }
          break;
        case _RiskFilter.medium:
          if (a.risk != AdvisoryRisk.medium) return false;
          break;
        case _RiskFilter.low:
          if (a.risk != AdvisoryRisk.low) return false;
          break;
        case _RiskFilter.all:
          break;
      }
      if (q.isEmpty) return true;
      return a.packageName.toLowerCase().contains(q) ||
          a.issue.toLowerCase().contains(q) ||
          a.cves.any((c) => c.toLowerCase().contains(q));
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    final isBusy = ref.watch(shellServiceProvider.select((s) => s.isRunning));
    final scheme = Theme.of(context).colorScheme;
    final result = _scanResult;
    final filtered = _filteredAdvisories;
    final hasUpgradable =
        result?.advisories.any((a) => a.isUpgradable) ?? false;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(28, 22, 28, 0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Text(
                    'Security',
                    style: Theme.of(context)
                        .textTheme
                        .headlineSmall
                        ?.copyWith(fontWeight: FontWeight.w700),
                  ),
                  const Spacer(),
                  if (hasUpgradable) ...[
                    AppButton(
                      label: 'Apply Fixes',
                      icon: Icons.system_update_alt_rounded,
                      isPill: true,
                      onPressed: isBusy ? null : _upgradeSystem,
                    ),
                    const SizedBox(width: 10),
                  ],
                  AppButton(
                    label: 'Scan',
                    icon: Icons.shield_outlined,
                    variant: AppButtonVariant.tonal,
                    isPill: true,
                    isLoading: _isLoading,
                    onPressed: isBusy ? null : _runScan,
                  ),
                ],
              ),
              if (result != null && result.hasArchAudit) ...[
                const SizedBox(height: 16),
                Row(
                  children: [
                    Expanded(
                      child: _SummaryCard(
                        icon: Icons.security_rounded,
                        label: 'Total Advisories',
                        value: '${result.advisories.length}',
                        color: scheme.primary,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: _SummaryCard(
                        icon: Icons.gpp_bad_outlined,
                        label: 'High / Critical',
                        value: '${result.highOrCriticalCount}',
                        color: scheme.error,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: _SummaryCard(
                        icon: Icons.warning_amber_rounded,
                        label: 'Medium',
                        value: '${result.mediumCount}',
                        color: Colors.orange,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: _SummaryCard(
                        icon: Icons.info_outline_rounded,
                        label: 'Low',
                        value: '${result.lowCount}',
                        color: scheme.tertiary,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                Row(
                  children: [
                    Expanded(
                      child: AppSearchField(
                        controller: _searchController,
                        hintText: 'Filter by package, CVE, or issue...',
                        onChanged: (_) => setState(() {}),
                        onClear: () => setState(() {}),
                      ),
                    ),
                    const SizedBox(width: 12),
                    SourceFilterDropdown<_RiskFilter>(
                      height: 48,
                      value: _filter,
                      options: [
                        SourceFilterOption(
                          value: _RiskFilter.all,
                          label: 'All (${result.advisories.length})',
                          icon: Icons.shield_outlined,
                        ),
                        SourceFilterOption(
                          value: _RiskFilter.high,
                          label: 'High (${result.highOrCriticalCount})',
                          icon: Icons.gpp_bad_outlined,
                        ),
                        SourceFilterOption(
                          value: _RiskFilter.medium,
                          label: 'Medium (${result.mediumCount})',
                          icon: Icons.warning_amber_rounded,
                        ),
                        SourceFilterOption(
                          value: _RiskFilter.low,
                          label: 'Low (${result.lowCount})',
                          icon: Icons.info_outline_rounded,
                        ),
                      ],
                      onChanged: (val) => setState(() => _filter = val),
                    ),
                  ],
                ),
              ],
              const SizedBox(height: 16),
            ],
          ),
        ),
        Expanded(
          child: _isLoading
              ? const Center(child: CircularProgressIndicator())
              : result == null || !result.hasArchAudit
                  ? Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 28),
                      child: EmptyStateView(
                        icon: Icons.shield_outlined,
                        title: 'arch-audit is not installed',
                        subtitle:
                            'Install arch-audit from the official Arch repository to scan installed packages for known CVEs.',
                        action: AppButton(
                          label: 'Install arch-audit',
                          icon: Icons.download_rounded,
                          isPill: true,
                          onPressed: isBusy ? null : _installArchAudit,
                        ),
                      ),
                    )
                  : filtered.isEmpty
                      ? Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 28),
                          child: EmptyStateView(
                            icon: Icons.verified_user_rounded,
                            iconColor: Colors.green,
                            iconBackgroundColor:
                                Colors.green.withValues(alpha: 0.14),
                            title: result.advisories.isEmpty
                                ? 'No known vulnerabilities'
                                : 'No matching advisories',
                            subtitle: result.advisories.isEmpty
                                ? 'All installed packages passed the Arch security audit.'
                                : 'Try clearing the search or risk filter.',
                          ),
                        )
                      : Scrollbar(
                          controller: _scrollController,
                          child: ListView.separated(
                            controller: _scrollController,
                            padding: const EdgeInsets.fromLTRB(28, 0, 28, 24),
                            itemCount: filtered.length,
                            separatorBuilder: (_, __) =>
                                const SizedBox(height: 12),
                            itemBuilder: (context, index) => _AdvisoryCard(
                              advisory: filtered[index],
                            ),
                          ),
                        ),
        ),
      ],
    );
  }
}

class _SummaryCard extends StatelessWidget {
  const _SummaryCard({
    required this.icon,
    required this.label,
    required this.value,
    required this.color,
  });

  final IconData icon;
  final String label;
  final String value;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Card(
      color: scheme.surfaceContainerLow,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        child: Row(
          children: [
            Container(
              width: 38,
              height: 38,
              decoration: BoxDecoration(
                color: color.withValues(alpha: 0.14),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(icon, color: color, size: 20),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    value,
                    style: Theme.of(context).textTheme.titleLarge?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                  ),
                  Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.labelSmall?.copyWith(
                          color: scheme.onSurfaceVariant,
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

class _AdvisoryCard extends StatefulWidget {
  const _AdvisoryCard({required this.advisory});

  final SecurityAdvisory advisory;

  @override
  State<_AdvisoryCard> createState() => _AdvisoryCardState();
}

class _AdvisoryCardState extends State<_AdvisoryCard> {
  bool _showAllCves = false;

  @override
  Widget build(BuildContext context) {
    final advisory = widget.advisory;
    final scheme = Theme.of(context).colorScheme;
    final riskColor = switch (advisory.risk) {
      AdvisoryRisk.critical || AdvisoryRisk.high => scheme.error,
      AdvisoryRisk.medium => Colors.orange,
      AdvisoryRisk.low => scheme.primary,
    };

    const previewLimit = 5;
    final visibleCves = _showAllCves
        ? advisory.cves
        : advisory.cves.take(previewLimit).toList();
    final hiddenCount = advisory.cves.length - visibleCves.length;

    return Card(
      color: scheme.surfaceContainerLow,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 36,
                  height: 36,
                  decoration: BoxDecoration(
                    color: riskColor.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Icon(
                    advisory.risk == AdvisoryRisk.high ||
                            advisory.risk == AdvisoryRisk.critical
                        ? Icons.gpp_bad_outlined
                        : Icons.shield_outlined,
                    color: riskColor,
                    size: 20,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Text(
                            advisory.packageName,
                            style: Theme.of(context)
                                .textTheme
                                .titleMedium
                                ?.copyWith(fontWeight: FontWeight.w700),
                          ),
                          const SizedBox(width: 8),
                          Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 9, vertical: 3),
                            decoration: BoxDecoration(
                              color: riskColor.withValues(alpha: 0.14),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Text(
                              advisory.riskLabel,
                              style: Theme.of(context)
                                  .textTheme
                                  .labelSmall
                                  ?.copyWith(
                                    color: riskColor,
                                    fontWeight: FontWeight.w700,
                                  ),
                            ),
                          ),
                          if (advisory.isUpgradable) ...[
                            const SizedBox(width: 8),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 8, vertical: 3),
                              decoration: BoxDecoration(
                                color: Colors.green.withValues(alpha: 0.14),
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Text(
                                'Fix available',
                                style: Theme.of(context)
                                    .textTheme
                                    .labelSmall
                                    ?.copyWith(
                                      color: Colors.green,
                                      fontWeight: FontWeight.w700,
                                    ),
                              ),
                            ),
                          ],
                        ],
                      ),
                      const SizedBox(height: 4),
                      Text(
                        advisory.issue,
                        style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                              color: scheme.onSurfaceVariant,
                            ),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  tooltip: 'Copy Advisory',
                  icon: const Icon(Icons.copy_all_rounded, size: 18),
                  onPressed: () {
                    Clipboard.setData(ClipboardData(text: advisory.rawLine));
                    showAppToast(
                      context,
                      'Copied advisory for ${advisory.packageName}',
                    );
                  },
                ),
              ],
            ),
            if (advisory.cves.isNotEmpty) ...[
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                children: [
                  ...visibleCves.map((cve) {
                    return ActionChip(
                      avatar: Icon(
                        Icons.open_in_new_rounded,
                        size: 13,
                        color: scheme.onSurfaceVariant,
                      ),
                      label: Text(
                        cve,
                        style: GoogleFonts.jetBrainsMono(
                          fontSize: 11.5,
                          color: scheme.onSurface,
                        ),
                      ),
                      visualDensity: VisualDensity.compact,
                      side: BorderSide.none,
                      backgroundColor: scheme.surfaceContainerHighest,
                      onPressed: () {
                        launchUrl(
                          Uri.parse('https://security.archlinux.org/$cve'),
                        );
                      },
                    );
                  }),
                  if (hiddenCount > 0)
                    ActionChip(
                      label: Text('+$hiddenCount more'),
                      visualDensity: VisualDensity.compact,
                      side: BorderSide.none,
                      backgroundColor: scheme.secondaryContainer,
                      onPressed: () => setState(() => _showAllCves = true),
                    )
                  else if (_showAllCves && advisory.cves.length > previewLimit)
                    ActionChip(
                      label: const Text('Show less'),
                      visualDensity: VisualDensity.compact,
                      side: BorderSide.none,
                      backgroundColor: scheme.surfaceContainerHighest,
                      onPressed: () => setState(() => _showAllCves = false),
                    ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}
