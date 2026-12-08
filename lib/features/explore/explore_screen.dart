import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/models/package_item.dart';
import '../../core/services/shell_service.dart';
import '../../shared/widgets/app_search_field.dart';
import '../../shared/widgets/empty_state_view.dart';
import '../../shared/widgets/package_card.dart';
import '../../shared/widgets/source_filter_dropdown.dart';
import 'package_repository.dart';

class ExploreScreen extends ConsumerStatefulWidget {
  const ExploreScreen({super.key});

  @override
  ConsumerState<ExploreScreen> createState() => _ExploreScreenState();
}

class _ExploreScreenState extends ConsumerState<ExploreScreen> {
  final TextEditingController _searchController = TextEditingController();
  SearchSourceFilter _filter = SearchSourceFilter.all;
  List<PackageItem> _results = [];
  bool _isLoading = false;
  bool _hasSearched = false;

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _performSearch([String? overrideQuery]) async {
    final query = (overrideQuery ?? _searchController.text).trim();
    if (query.isEmpty) return;
    if (overrideQuery != null) {
      _searchController.text = query;
    }

    setState(() {
      _isLoading = true;
      _hasSearched = true;
    });

    final repo = ref.read(packageRepositoryProvider);
    final items = await repo.search(query, filter: _filter);

    if (!mounted) return;
    setState(() {
      _results = items;
      _isLoading = false;
    });
  }

  Future<void> _handleInstall(PackageItem item) async {
    final repo = ref.read(packageRepositoryProvider);
    final ok = await repo.install(item);
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          ok
              ? 'Installed ${item.name} (${item.source.label})'
              : 'Failed to install ${item.name}. Check console output.',
        ),
      ),
    );
    if (ok) await _performSearch();
  }

  Future<void> _handleRemove(PackageItem item) async {
    final repo = ref.read(packageRepositoryProvider);
    final ok = await repo.remove(item);
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          ok
              ? 'Removed ${item.name}'
              : 'Failed to remove ${item.name}. Check console output.',
        ),
      ),
    );
    if (ok) await _performSearch();
  }

  @override
  Widget build(BuildContext context) {
    final isBusy = ref.watch(shellServiceProvider.select((s) => s.isRunning));
    final backends = ref.watch(availableBackendsProvider).valueOrNull;
    final scheme = Theme.of(context).colorScheme;

    final filterOptions = <SourceFilterOption<SearchSourceFilter>>[
      const SourceFilterOption(
        value: SearchSourceFilter.all,
        label: 'All Sources',
        icon: Icons.apps_rounded,
      ),
      if (backends?.hasPacman ?? false)
        const SourceFilterOption(
          value: SearchSourceFilter.pacman,
          label: 'Pacman',
          icon: Icons.inventory_2_outlined,
        ),
      if ((backends?.hasAnyAurHelper ?? false) || kIsWeb)
        const SourceFilterOption(
          value: SearchSourceFilter.aur,
          label: 'AUR',
          icon: Icons.build_circle_outlined,
        ),
      if (backends?.hasChaoticAur ?? false)
        const SourceFilterOption(
          value: SearchSourceFilter.chaoticAur,
          label: 'Chaotic-AUR',
          icon: Icons.bolt_rounded,
        ),
      if (backends?.hasFlatpak ?? false)
        const SourceFilterOption(
          value: SearchSourceFilter.flatpak,
          label: 'Flatpak',
          icon: Icons.layers_outlined,
        ),
      if (backends?.hasSnap ?? false)
        const SourceFilterOption(
          value: SearchSourceFilter.snap,
          label: 'Snap',
          icon: Icons.widgets_outlined,
        ),
    ];

    final effectiveFilter = filterOptions.any((o) => o.value == _filter)
        ? _filter
        : SearchSourceFilter.all;

    return Padding(
      padding: const EdgeInsets.fromLTRB(28, 22, 28, 18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Explore',
            style: Theme.of(context)
                .textTheme
                .headlineSmall
                ?.copyWith(fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: AppSearchField(
                  controller: _searchController,
                  hintText: 'Search packages...',
                  onChanged: (_) => setState(() {}),
                  onSubmitted: (_) => _performSearch(),
                  onClear: () => setState(() {
                    _results = [];
                    _hasSearched = false;
                  }),
                  actionLabel: 'Search',
                  isActionLoading: _isLoading,
                  onActionPressed: () => _performSearch(),
                ),
              ),
              const SizedBox(width: 12),
              SourceFilterDropdown<SearchSourceFilter>(
                height: 48,
                value: effectiveFilter,
                options: filterOptions,
                onChanged: (val) {
                  setState(() => _filter = val);
                  if (_searchController.text.trim().isNotEmpty) {
                    _performSearch();
                  }
                },
              ),
            ],
          ),
          const SizedBox(height: 18),
          Expanded(
            child: _isLoading
                ? const Center(child: CircularProgressIndicator())
                : !_hasSearched
                    ? const EmptyStateView(
                        icon: Icons.search_rounded,
                        title: 'Search packages',
                        subtitle:
                            'Type a package name above to search across all sources.',
                      )
                    : _results.isEmpty
                        ? EmptyStateView(
                            icon: Icons.search_off_rounded,
                            title: 'No packages found',
                            subtitle:
                                'No results matched "${_searchController.text.trim()}".',
                          )
                        : LayoutBuilder(
                            builder: (context, constraints) {
                              final cols = constraints.maxWidth >= 1050
                                  ? 3
                                  : constraints.maxWidth >= 680
                                      ? 2
                                      : 1;
                              return GridView.builder(
                                gridDelegate:
                                    SliverGridDelegateWithFixedCrossAxisCount(
                                  crossAxisCount: cols,
                                  crossAxisSpacing: 14,
                                  mainAxisSpacing: 14,
                                  mainAxisExtent: 192,
                                ),
                                itemCount: _results.length,
                                itemBuilder: (context, index) {
                                  final item = _results[index];
                                  return PackageCard(
                                    item: item,
                                    isBusy: isBusy,
                                    onInstall: () => _handleInstall(item),
                                    onRemove: () => _handleRemove(item),
                                  );
                                },
                              );
                            },
                          ),
          ),
        ],
      ),
    );
  }
}
