import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../core/services/shell_service.dart';
import '../../core/utils/app_toast.dart';
import '../../shared/widgets/app_button.dart';
import '../../shared/widgets/app_search_field.dart';
import '../../shared/widgets/empty_state_view.dart';
import '../../shared/widgets/source_filter_dropdown.dart';
import 'error_logs_service.dart';

class ErrorLogsScreen extends ConsumerStatefulWidget {
  const ErrorLogsScreen({super.key});

  @override
  ConsumerState<ErrorLogsScreen> createState() => _ErrorLogsScreenState();
}

class _ErrorLogsScreenState extends ConsumerState<ErrorLogsScreen> {
  final TextEditingController _filterController = TextEditingController();
  LogScope _scope = LogScope.system;
  List<FailedServiceItem> _failedServices = [];
  List<SystemLogEntry> _logs = [];
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _loadAll();
  }

  @override
  
  void dispose() {
    _filterController.dispose();
    super.dispose();
  }

  Future<void> _loadAll() async {
    setState(() => _isLoading = true);
    final service = ref.read(errorLogsServiceProvider);
    final results = await Future.wait([
      service.listFailedServices(),
      service.fetchJournalLogs(_scope),
    ]);
    if (!mounted) return;
    setState(() {
      _failedServices = results[0] as List<FailedServiceItem>;
      _logs = results[1] as List<SystemLogEntry>;
      _isLoading = false;
    });
  }

  List<SystemLogEntry> get _filteredLogs {
    final q = _filterController.text.trim().toLowerCase();
    if (q.isEmpty) return _logs;
    return _logs
        .where((e) =>
            e.unit.toLowerCase().contains(q) ||
            e.message.toLowerCase().contains(q))
        .toList();
  }

  Future<void> _showUnitLogs(FailedServiceItem item) async {
    final logs = await ref
        .read(errorLogsServiceProvider)
        .getUnitLogs(item.unit, isUser: item.isUser);
    if (!mounted) return;
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(item.unit),
        content: SizedBox(
          width: 680,
          height: 400,
          child: Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: const Color(0xFF0D1117),
              borderRadius: BorderRadius.circular(10),
            ),
            child: SingleChildScrollView(
              child: SelectableText(
                logs,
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

  Future<void> _restartUnit(FailedServiceItem item) async {
    final code = await ref
        .read(errorLogsServiceProvider)
        .restartUnit(item.unit, isUser: item.isUser);
    if (!mounted) return;
    showAppToast(
      context,
      code == 0
          ? 'Restarted ${item.unit}'
          : 'Failed to restart ${item.unit}. Check console output.',
    );
    await _loadAll();
  }

  Future<void> _resetUnit(FailedServiceItem item) async {
    final code = await ref
        .read(errorLogsServiceProvider)
        .resetFailedUnit(item.unit, isUser: item.isUser);
    if (!mounted) return;
    showAppToast(
      context,
      code == 0 ? 'Cleared ${item.unit}' : 'Failed to clear ${item.unit}.',
    );
    await _loadAll();
  }

  @override
  Widget build(BuildContext context) {
    final isBusy = ref.watch(shellServiceProvider.select((s) => s.isRunning));
    final scheme = Theme.of(context).colorScheme;
    final filtered = _filteredLogs;

    return Padding(
      padding: const EdgeInsets.fromLTRB(28, 22, 28, 18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(
                'Error Logs',
                style: Theme.of(context)
                    .textTheme
                    .headlineSmall
                    ?.copyWith(fontWeight: FontWeight.w700),
              ),
              const Spacer(),
              if (filtered.isNotEmpty) ...[
                AppButton(
                  label: 'Copy',
                  icon: Icons.copy_all_rounded,
                  variant: AppButtonVariant.tonal,
                  isPill: true,
                  onPressed: () {
                    final text = filtered
                        .map((e) => '${e.timestamp} [${e.unit}] ${e.message}')
                        .join('\n');
                    Clipboard.setData(ClipboardData(text: text));
                    showAppToast(context, 'Error logs copied');
                  },
                ),
                const SizedBox(width: 8),
              ],
              AppButton(
                label: 'Refresh',
                icon: Icons.refresh_rounded,
                variant: AppButtonVariant.tonal,
                isPill: true,
                isLoading: _isLoading,
                onPressed: _loadAll,
              ),
            ],
          ),
          const SizedBox(height: 18),

          if (_failedServices.isNotEmpty) ...[
            Text(
              'Failed Systemd Services (${_failedServices.length})',
              style: Theme.of(context).textTheme.titleSmall?.copyWith(
                    color: scheme.error,
                    fontWeight: FontWeight.w600,
                  ),
            ),
            const SizedBox(height: 8),
            Card(
              child: Column(
                children: [
                  for (var i = 0; i < _failedServices.length; i++) ...[
                    if (i > 0) const Divider(),
                    Padding(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 16, vertical: 10),
                      child: Row(
                        children: [
                          Icon(Icons.error_outline_rounded,
                              size: 19, color: scheme.error),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  _failedServices[i].unit,
                                  style: Theme.of(context)
                                      .textTheme
                                      .bodyMedium
                                      ?.copyWith(fontWeight: FontWeight.w600),
                                ),
                                if (_failedServices[i].description.isNotEmpty)
                                  Text(
                                    _failedServices[i].description,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: Theme.of(context)
                                        .textTheme
                                        .bodySmall
                                        ?.copyWith(
                                            color: scheme.onSurfaceVariant),
                                  ),
                              ],
                            ),
                          ),
                          Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 8, vertical: 3),
                            decoration: BoxDecoration(
                              color: scheme.surfaceContainerHigh,
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: Text(
                              _failedServices[i].isUser ? 'user' : 'system',
                              style: Theme.of(context).textTheme.labelSmall,
                            ),
                          ),
                          const SizedBox(width: 8),
                          AppButton(
                            label: 'Logs',
                            variant: AppButtonVariant.tonal,
                            onPressed: () =>
                                _showUnitLogs(_failedServices[i]),
                          ),
                          const SizedBox(width: 6),
                          if (!_failedServices[i].unit.startsWith('app-')) ...[
                            AppButton(
                              label: 'Restart',
                              variant: AppButtonVariant.outlined,
                              onPressed: isBusy
                                  ? null
                                  : () => _restartUnit(_failedServices[i]),
                            ),
                            const SizedBox(width: 6),
                          ],
                          AppButton(
                            label: 'Clear',
                            variant: AppButtonVariant.outlined,
                            onPressed: isBusy
                                ? null
                                : () => _resetUnit(_failedServices[i]),
                          ),
                        ],
                      ),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 16),
          ],

          Row(
            children: [
              Expanded(
                child: AppSearchField(
                  controller: _filterController,
                  height: 48,
                  hintText: 'Filter logs by unit or message...',
                  onChanged: (_) => setState(() {}),
                  onClear: () => setState(() {}),
                ),
              ),
              const SizedBox(width: 12),
              SourceFilterDropdown<LogScope>(
                height: 48,
                value: _scope,
                options: const [
                  SourceFilterOption(
                    value: LogScope.system,
                    label: 'System Errors',
                    icon: Icons.error_outline_rounded,
                  ),
                  SourceFilterOption(
                    value: LogScope.kernel,
                    label: 'Kernel Errors',
                    icon: Icons.memory_rounded,
                  ),
                  SourceFilterOption(
                    value: LogScope.warnings,
                    label: 'Warnings+',
                    icon: Icons.warning_amber_rounded,
                  ),
                ],
                onChanged: (val) {
                  setState(() => _scope = val);
                  _loadAll();
                },
              ),
            ],
          ),
          const SizedBox(height: 16),

          Expanded(
            child: _isLoading
                ? const Center(child: CircularProgressIndicator())
                : filtered.isEmpty
                    ? EmptyStateView(
                        icon: Icons.check_rounded,
                        iconColor: scheme.onSecondaryContainer,
                        iconBackgroundColor: scheme.secondaryContainer,
                        title: 'No errors in current boot',
                        subtitle:
                            'No matching journalctl or systemd errors found.',
                      )
                    : Card(
                        color: const Color(0xFF0D1117),
                        clipBehavior: Clip.antiAlias,
                        child: ListView.separated(
                          padding: const EdgeInsets.all(14),
                          itemCount: filtered.length,
                          separatorBuilder: (_, __) => const SizedBox(height: 6),
                          itemBuilder: (context, index) {
                            final entry = filtered[index];
                            final (sevColor, sevLabel) = switch (entry.severity) {
                              ErrorSeverity.important => (
                                  const Color(0xFFF85149),
                                  'Important',
                                ),
                              ErrorSeverity.review => (
                                  Colors.orangeAccent,
                                  'Review',
                                ),
                              ErrorSeverity.ignorable => (
                                  Colors.white54,
                                  'Ignorable',
                                ),
                            };
                            return Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                if (entry.timestamp.isNotEmpty) ...[
                                  Text(
                                    entry.timestamp,
                                    style: GoogleFonts.jetBrainsMono(
                                      fontSize: 12,
                                      color: Colors.white54,
                                    ),
                                  ),
                                  const SizedBox(width: 10),
                                ],
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 6, vertical: 1),
                                  decoration: BoxDecoration(
                                    color: sevColor.withValues(alpha: 0.16),
                                    borderRadius: BorderRadius.circular(5),
                                  ),
                                  child: Text(
                                    sevLabel,
                                    style: GoogleFonts.jetBrainsMono(
                                      fontSize: 11,
                                      color: sevColor,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 6, vertical: 1),
                                  decoration: BoxDecoration(
                                    color: Colors.white.withValues(alpha: 0.08),
                                    borderRadius: BorderRadius.circular(5),
                                  ),
                                  child: Text(
                                    entry.unit,
                                    style: GoogleFonts.jetBrainsMono(
                                      fontSize: 11.5,
                                      color: Colors.white70,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: SelectableText(
                                    entry.message,
                                    style: GoogleFonts.jetBrainsMono(
                                      fontSize: 12,
                                      color: entry.severity ==
                                              ErrorSeverity.ignorable
                                          ? Colors.white60
                                          : const Color(0xFFE6EDF3),
                                    ),
                                  ),
                                ),
                              ],
                            );
                          },
                        ),
                      ),
          ),
        ],
      ),
    );
  }
}
