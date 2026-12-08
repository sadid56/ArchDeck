import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/models/package_item.dart';
import '../../core/services/shell_service.dart';
import '../../core/utils/app_toast.dart';
import '../../shared/widgets/app_button.dart';
import '../../shared/widgets/app_search_field.dart';
import '../../shared/widgets/empty_state_view.dart';
import '../../shared/widgets/package_card.dart';
import 'kde_widgets_service.dart';

enum _WidgetsTabMode { installed, store }

class WidgetsScreen extends ConsumerStatefulWidget {
  const WidgetsScreen({super.key});

  @override
  ConsumerState<WidgetsScreen> createState() => _WidgetsScreenState();
}

class _WidgetsScreenState extends ConsumerState<WidgetsScreen> {
  final TextEditingController _searchController = TextEditingController();
  _WidgetsTabMode _mode = _WidgetsTabMode.installed;

  List<PackageItem> _installed = [];
  List<PackageItem> _storeResults = [];
  List<UpdateItem> _updates = [];
  bool _isLoading = true;
  bool _hasSearchedStore = false;

  @override
  void initState() {
    super.initState();
    _loadInstalledAndUpdates();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _loadInstalledAndUpdates() async {
    setState(() => _isLoading = true);
    final service = ref.read(kdeWidgetsServiceProvider);
    final installed = await service.listInstalled();
    final updates = installed.isNotEmpty
        ? await service.checkUpdates()
        : <UpdateItem>[];
    if (!mounted) return;
    setState(() {
      _installed = installed;
      _updates = updates;
      _isLoading = false;
    });
  }

  Future<void> _loadFeaturedStore() async {
    setState(() {
      _isLoading = true;
      _hasSearchedStore = false;
    });
    final results = await ref.read(kdeWidgetsServiceProvider).featuredStore();
    if (!mounted) return;
    setState(() {
      _storeResults = results;
      _isLoading = false;
    });
  }

  Future<void> _searchStore() async {
    final q = _searchController.text.trim();
    if (q.isEmpty) {
      await _loadFeaturedStore();
      return;
    }
    setState(() {
      _isLoading = true;
      _hasSearchedStore = true;
    });
    final results = await ref.read(kdeWidgetsServiceProvider).searchStore(q);
    if (!mounted) return;
    setState(() {
      _storeResults = results;
      _isLoading = false;
    });
  }

  Future<void> _installWidget(PackageItem item) async {
    final url = item.execPath ?? '';
    final ok = await ref
        .read(kdeWidgetsServiceProvider)
        .installFromUrl(item.name, url);
    if (!mounted) return;
    showAppToast(
      context,
      ok
          ? 'Installed widget ${item.name}'
          : 'Failed to install ${item.name}. Check console output.',
    );
    if (ok) {
      await _loadInstalledAndUpdates();
      if (_hasSearchedStore) await _searchStore();
    }
  }

  Future<void> _removeWidget(PackageItem item) async {
    final code = await ref.read(kdeWidgetsServiceProvider).remove(item.id);
    if (!mounted) return;
    showAppToast(
      context,
      code == 0
          ? 'Removed widget ${item.name}'
          : 'Failed to remove ${item.name}. Check console output.',
    );
    if (code == 0) await _loadInstalledAndUpdates();
  }

  Future<void> _updateSingleWidget(UpdateItem update) async {
    final service = ref.read(kdeWidgetsServiceProvider);
    final ok = await service.upgradeWidget(update);
    if (!mounted) return;
    showAppToast(
      context,
      ok ? 'Updated ${update.name}' : 'Failed to update ${update.name}',
    );
    await _loadInstalledAndUpdates();
  }

  Future<void> _updateAllWidgets() async {
    final service = ref.read(kdeWidgetsServiceProvider);
    for (final u in _updates) {
      await service.upgradeWidget(u);
    }
    await _loadInstalledAndUpdates();
  }

  @override
  Widget build(BuildContext context) {
    final isBusy = ref.watch(shellServiceProvider.select((s) => s.isRunning));
    final scheme = Theme.of(context).colorScheme;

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
                'Widgets',
                style: Theme.of(context)
                    .textTheme
                    .headlineSmall
                    ?.copyWith(fontWeight: FontWeight.w700),
              ),
              const Spacer(),
              SegmentedButton<_WidgetsTabMode>(
                showSelectedIcon: false,
                segments: [
                  ButtonSegment(
                    value: _WidgetsTabMode.installed,
                    label: Text(
                      _installed.isEmpty
                          ? 'Installed'
                          : 'Installed (${_installed.length})',
                      softWrap: false,
                      maxLines: 1,
                    ),
                  ),
                  const ButtonSegment(
                    value: _WidgetsTabMode.store,
                    label: Text('KDE Store', softWrap: false, maxLines: 1),
                  ),
                ],
                selected: {_mode},
                onSelectionChanged: (val) {
                  final next = val.first;
                  setState(() => _mode = next);
                  if (next == _WidgetsTabMode.store &&
                      _storeResults.isEmpty &&
                      !_hasSearchedStore) {
                    _loadFeaturedStore();
                  }
                },
              ),
              const SizedBox(width: 10),
              if (_mode == _WidgetsTabMode.installed &&
                  _updates.isNotEmpty) ...[
                AppButton(
                  label: 'Update (${_updates.length})',
                  icon: Icons.system_update_alt_rounded,
                  isPill: true,
                  onPressed: isBusy ? null : _updateAllWidgets,
                ),
                const SizedBox(width: 8),
              ],
              AppButton(
                label: 'Refresh',
                icon: Icons.refresh_rounded,
                variant: AppButtonVariant.tonal,
                isPill: true,
                isLoading: _isLoading,
                onPressed: _loadInstalledAndUpdates,
              ),
            ],
          ),
          if (_mode == _WidgetsTabMode.store) ...[
            const SizedBox(height: 18),
            AppSearchField(
              controller: _searchController,
              hintText: 'Search KDE widgets...',
              onChanged: (_) => setState(() {}),
              onSubmitted: (_) => _searchStore(),
              onClear: _loadFeaturedStore,
              actionLabel: 'Search',
              isActionLoading: _isLoading,
              onActionPressed: _searchStore,
            ),
          ],
              const SizedBox(height: 18),
            ],
          ),
        ),
        Expanded(
          child: _isLoading
              ? const Center(child: CircularProgressIndicator())
              : _mode == _WidgetsTabMode.installed
                  ? _buildInstalledGrid(isBusy)
                  : _buildStoreGrid(isBusy, scheme),
        ),
      ],
    );
  }

  Widget _buildInstalledGrid(bool isBusy) {
    if (_installed.isEmpty) {
      return EmptyStateView(
        icon: Icons.extension_outlined,
        title: 'No custom KDE widgets installed',
        subtitle: 'Switch to KDE Store to search and install Plasma widgets.',
        action: AppButton(
          label: 'Browse KDE Store',
          icon: Icons.explore_outlined,
          variant: AppButtonVariant.tonal,
          isPill: true,
          onPressed: () => setState(() => _mode = _WidgetsTabMode.store),
        ),
      );
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        final cols = constraints.maxWidth >= 900
            ? 3
            : constraints.maxWidth >= 560
                ? 2
                : 1;
        return GridView.builder(
          padding: const EdgeInsets.fromLTRB(28, 0, 28, 18),
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: cols,
            crossAxisSpacing: 14,
            mainAxisSpacing: 14,
            mainAxisExtent: 158,
          ),
          itemCount: _installed.length,
          itemBuilder: (context, index) {
            final item = _installed[index];
            final pendingUpdate = _updates
                .cast<UpdateItem?>()
                .firstWhere((u) => u?.id == item.id, orElse: () => null);
            return PackageCard(
              item: item,
              isBusy: isBusy,
              showInstalledBadge: false,
              updateVersion: pendingUpdate?.newVersion,
              onUpdate: pendingUpdate != null
                  ? () => _updateSingleWidget(pendingUpdate)
                  : null,
              onRemove: () => _removeWidget(item),
            );
          },
        );
      },
    );
  }

  Widget _buildStoreGrid(bool isBusy, ColorScheme scheme) {
    if (_storeResults.isEmpty) {
      return EmptyStateView(
        icon: Icons.extension_outlined,
        title: _hasSearchedStore ? 'No widgets found' : 'No widgets available',
        subtitle: _hasSearchedStore
            ? 'No results matched "${_searchController.text.trim()}".'
            : 'Try searching for a Plasma widget above.',
      );
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        final cols = constraints.maxWidth >= 900
            ? 3
            : constraints.maxWidth >= 560
                ? 2
                : 1;
        return GridView.builder(
          padding: const EdgeInsets.fromLTRB(28, 0, 28, 18),
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: cols,
            crossAxisSpacing: 14,
            mainAxisSpacing: 14,
            mainAxisExtent: 158,
          ),
          itemCount: _storeResults.length,
          itemBuilder: (context, index) {
            final item = _storeResults[index];
            return PackageCard(
              item: item,
              isBusy: isBusy,
              onInstall: () => _installWidget(item),
            );
          },
        );
      },
    );
  }
}
