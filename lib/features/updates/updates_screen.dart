import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/models/package_item.dart';
import '../../shared/widgets/empty_state_view.dart';
import 'updates_service.dart';

class UpdatesScreen extends ConsumerStatefulWidget {
  const UpdatesScreen({super.key});

  @override
  ConsumerState<UpdatesScreen> createState() => _UpdatesScreenState();
}

class _UpdatesScreenState extends ConsumerState<UpdatesScreen> {
  @override
  void initState() {
    super.initState();
    Future.microtask(() => ref.read(updatesProvider.notifier).checkAll());
  }

  String _formatLastChecked(DateTime? dt) {
    if (dt == null) return '';
    final h = dt.hour.toString().padLeft(2, '0');
    final m = dt.minute.toString().padLeft(2, '0');
    return 'Checked $h:$m';
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(updatesProvider);
    final notifier = ref.read(updatesProvider.notifier);
    final scheme = Theme.of(context).colorScheme;

    final grouped = <PackageSource, List<UpdateItem>>{};
    for (final u in state.updates) {
      grouped.putIfAbsent(u.source, () => []).add(u);
    }

    final checkedLabel =
        state.isChecking ? 'Checking...' : _formatLastChecked(state.lastChecked);

    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 20, 24, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(
                'Updates',
                style: Theme.of(context)
                    .textTheme
                    .titleLarge
                    ?.copyWith(fontWeight: FontWeight.w700),
              ),
              if (checkedLabel.isNotEmpty) ...[
                const SizedBox(width: 10),
                Text(
                  checkedLabel,
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                ),
              ],
              const Spacer(),
              FilledButton.tonalIcon(
                onPressed: state.isChecking || state.isUpdating
                    ? null
                    : notifier.checkAll,
                icon: state.isChecking
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.refresh_rounded, size: 18),
                label: const Text('Check Updates'),
              ),
              const SizedBox(width: 10),
              FilledButton.icon(
                onPressed: state.updates.isEmpty ||
                        state.isChecking ||
                        state.isUpdating
                    ? null
                    : notifier.updateAll,
                icon: state.isUpdating
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.system_update_alt_rounded, size: 18),
                label: Text(
                  state.isUpdating
                      ? 'Updating...'
                      : 'Update All (${state.updates.length})',
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Expanded(
            child: state.isChecking && state.updates.isEmpty
                ? const Center(child: CircularProgressIndicator())
                : state.updates.isEmpty
                    ? EmptyStateView(
                        icon: Icons.check_rounded,
                        iconColor: scheme.onSecondaryContainer,
                        iconBackgroundColor: scheme.secondaryContainer,
                        title: 'Your system is up to date',
                        subtitle:
                            'No pending updates across Pacman, AUR, Flatpak, Snap, or AppImages.',
                        action: FilledButton.tonalIcon(
                          onPressed:
                              state.isChecking ? null : notifier.checkAll,
                          icon: const Icon(Icons.refresh_rounded, size: 18),
                          label: const Text('Check Again'),
                        ),
                      )
                    : ListView(
                        children: grouped.entries.map((entry) {
                          final source = entry.key;
                          final items = entry.value;
                          final badgeColor = source.badgeColor(scheme);
                          return Card(
                            margin: const EdgeInsets.only(bottom: 14),
                            child: Padding(
                              padding: const EdgeInsets.all(16),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      Icon(source.icon,
                                          color: badgeColor, size: 20),
                                      const SizedBox(width: 8),
                                      Text(
                                        '${source.label} (${items.length})',
                                        style: Theme.of(context)
                                            .textTheme
                                            .titleMedium
                                            ?.copyWith(
                                                fontWeight: FontWeight.w700),
                                      ),
                                    ],
                                  ),
                                  const Divider(height: 20),
                                  ...items.map(
                                    (u) => ListTile(
                                      dense: true,
                                      contentPadding: EdgeInsets.zero,
                                      title: Text(
                                        u.name,
                                        style: const TextStyle(
                                            fontWeight: FontWeight.w600),
                                      ),
                                      subtitle: u.repository != null
                                          ? Text(u.repository!)
                                          : null,
                                      trailing: Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          Text(
                                            u.currentVersion,
                                            style: TextStyle(
                                                color: scheme.onSurfaceVariant),
                                          ),
                                          const Padding(
                                            padding: EdgeInsets.symmetric(
                                                horizontal: 8),
                                            child: Icon(
                                                Icons.arrow_forward_rounded,
                                                size: 14),
                                          ),
                                          Container(
                                            padding: const EdgeInsets.symmetric(
                                                horizontal: 8, vertical: 3),
                                            decoration: BoxDecoration(
                                              color: badgeColor.withValues(
                                                  alpha: 0.15),
                                              borderRadius:
                                                  BorderRadius.circular(8),
                                            ),
                                            child: Text(
                                              u.newVersion,
                                              style: TextStyle(
                                                color: badgeColor,
                                                fontWeight: FontWeight.w700,
                                                fontSize: 12,
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          );
                        }).toList(),
                      ),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Icon(Icons.verified_user_outlined,
                  size: 14, color: scheme.onSurfaceVariant),
              const SizedBox(width: 6),
              Text(
                'System upgrades run full pacman -Syu via Polkit.',
                style: Theme.of(context).textTheme.labelSmall?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
