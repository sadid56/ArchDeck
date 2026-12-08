import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/models/package_item.dart';
import '../../core/services/self_update_service.dart';
import '../../core/utils/app_toast.dart';
import '../../shared/widgets/app_button.dart';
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
    final selfUpdate = ref.watch(selfUpdateProvider);
    final selfUpdateNotifier = ref.read(selfUpdateProvider.notifier);
    final scheme = Theme.of(context).colorScheme;

    final grouped = <PackageSource, List<UpdateItem>>{};
    for (final u in state.updates) {
      grouped.putIfAbsent(u.source, () => []).add(u);
    }

    final checkedLabel =
        state.isChecking ? 'Checking...' : _formatLastChecked(state.lastChecked);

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
                'Updates',
                style: Theme.of(context)
                    .textTheme
                    .headlineSmall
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
              AppButton(
                label: 'Check Updates',
                icon: Icons.refresh_rounded,
                variant: AppButtonVariant.tonal,
                isPill: true,
                isLoading: state.isChecking,
                onPressed: state.isUpdating ? null : notifier.checkAll,
              ),
              const SizedBox(width: 10),
              AppButton(
                label: state.isUpdating
                    ? 'Updating...'
                    : 'Update All (${state.updates.length})',
                icon: Icons.system_update_alt_rounded,
                isPill: true,
                isLoading: state.isUpdating,
                onPressed: state.updates.isEmpty || state.isChecking
                    ? null
                    : notifier.updateAll,
              ),
            ],
          ),
              const SizedBox(height: 16),
              if (selfUpdate.availableUpdate != null) ...[
                Card(
                  color: scheme.primaryContainer.withValues(alpha: 0.4),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 16, vertical: 12),
                    child: Row(
                      children: [
                        Icon(Icons.rocket_launch_outlined,
                            color: scheme.primary),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'ArchDeck ${selfUpdate.availableUpdate!.tagName} available',
                                style: Theme.of(context)
                                    .textTheme
                                    .titleSmall
                                    ?.copyWith(fontWeight: FontWeight.w700),
                              ),
                              Text(
                                'Current: v${SelfUpdateNotifier.currentVersion}',
                                style: Theme.of(context)
                                    .textTheme
                                    .bodySmall
                                    ?.copyWith(color: scheme.onSurfaceVariant),
                              ),
                            ],
                          ),
                        ),
                        AppButton(
                          label: 'Update ArchDeck',
                          icon: Icons.system_update_alt_rounded,
                          isPill: true,
                          isLoading: selfUpdate.isUpdating,
                          onPressed: () async {
                            final ok = await selfUpdateNotifier.applyUpdate();
                            if (!ok && context.mounted) {
                              showAppToast(
                                context,
                                ref.read(selfUpdateProvider).error ??
                                    'Could not self-update ArchDeck.',
                              );
                            }
                          },
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 12),
              ],
            ],
          ),
        ),
        Expanded(
          child: state.isChecking && state.updates.isEmpty
              ? const Center(child: CircularProgressIndicator())
              : state.updates.isEmpty
                  ? Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 28),
                      child: EmptyStateView(
                        icon: Icons.check_rounded,
                        iconColor: scheme.onSecondaryContainer,
                        iconBackgroundColor: scheme.secondaryContainer,
                        title: 'Your system is up to date',
                        subtitle:
                            'No pending updates across Pacman, AUR, Flatpak, Snap, or AppImages.',
                        action: AppButton(
                          label: 'Check Again',
                          icon: Icons.refresh_rounded,
                          variant: AppButtonVariant.tonal,
                          onPressed:
                              state.isChecking ? null : notifier.checkAll,
                        ),
                      ),
                    )
                  : ListView(
                      padding: const EdgeInsets.fromLTRB(28, 0, 28, 18),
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
          Padding(
            padding: const EdgeInsets.fromLTRB(28, 0, 28, 18),
            child: Row(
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
          ),
        ],
    );
  }
}
