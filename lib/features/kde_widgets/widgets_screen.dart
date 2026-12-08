import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/models/package_item.dart';
import '../../core/services/shell_service.dart';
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

  Future<void> _searchStore() async {
    final q = _searchController.text.trim();
    if (q.isEmpty) return;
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
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          ok
              ? 'Installed widget ${item.name}'
              : 'Failed to install ${item.name}. Check console output.',
        ),
      ),
    );
    if (ok) {
      await _loadInstalledAndUpdates();
      if (_hasSearchedStore) await _searchStore();
    }
  }

  Future<void> _removeWidget(PackageItem item) async {
    final code = await ref.read(kdeWidgetsServiceProvider).remove(item.id);
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          code == 0
              ? 'Removed widget ${item.name}'
              : 'Failed to remove ${item.name}. Check console output.',
        ),
      ),
    );
    if (code == 0) await _loadInstalledAndUpdates();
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

    return Padding(
      padding: const EdgeInsets.fromLTRB(28, 22, 28, 18),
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
                onSelectionChanged: (val) =>
                    setState(() => _mode = val.first),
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
              onClear: () => setState(() {
                _storeResults = [];
                _hasSearchedStore = false;
              }),
              actionLabel: 'Search',
              isActionLoading: _isLoading,
              onActionPressed: _searchStore,
            ),
          ],
          const SizedBox(height: 18),
          Expanded(
            child: _isLoading
                ? const Center(child: CircularProgressIndicator())
                : _mode == _WidgetsTabMode.installed
                    ? _buildInstalledGrid(isBusy)
                    : _buildStoreGrid(isBusy, scheme),
          ),
        ],
      ),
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
        final cols = constraints.maxWidth >= 1050
            ? 3
            : constraints.maxWidth >= 680
                ? 2
                : 1;
        return GridView.builder(
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: cols,
            crossAxisSpacing: 14,
            mainAxisSpacing: 14,
            mainAxisExtent: 192,
          ),
          itemCount: _installed.length,
          itemBuilder: (context, index) {
            final item = _installed[index];
            return PackageCard(
              item: item,
              isBusy: isBusy,
              onRemove: () => _removeWidget(item),
            );
          },
        );
      },
    );
  }

  Widget _buildStoreGrid(bool isBusy, ColorScheme scheme) {
    if (!_hasSearchedStore) {
      return const EmptyStateView(
        icon: Icons.extension_outlined,
        title: 'Search KDE Store',
        subtitle: 'Find and install Plasma widgets without Discover.',
      );
    }
    if (_storeResults.isEmpty) {
      return EmptyStateView(
        icon: Icons.search_off_rounded,
        title: 'No widgets found',
        subtitle: 'No results matched "${_searchController.text.trim()}".',
      );
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        final cols = constraints.maxWidth >= 1050
            ? 3
            : constraints.maxWidth >= 680
                ? 2
                : 1;
        return GridView.builder(
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: cols,
            crossAxisSpacing: 14,
            mainAxisSpacing: 14,
            mainAxisExtent: 192,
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
