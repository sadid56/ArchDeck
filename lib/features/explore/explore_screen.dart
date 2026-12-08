import 'dart:async';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/models/package_item.dart';
import '../../core/services/shell_service.dart';
import '../../core/utils/app_toast.dart';
import '../../shared/widgets/app_button.dart';
import '../../shared/widgets/app_search_field.dart';
import '../../shared/widgets/empty_state_view.dart';
import '../../shared/widgets/package_card.dart';
import '../../shared/widgets/removal_risk_dialog.dart';
import '../../shared/widgets/source_filter_dropdown.dart';
import 'package_repository.dart';

class ExploreScreen extends ConsumerStatefulWidget {
  const ExploreScreen({super.key});

  @override
  ConsumerState<ExploreScreen> createState() => _ExploreScreenState();
}

class _ExploreScreenState extends ConsumerState<ExploreScreen> {
  static const int _pageSize = 20;

  final TextEditingController _searchController = TextEditingController();
  final ScrollController _scrollController = ScrollController();
  SearchSourceFilter _filter = SearchSourceFilter.all;
  ExploreCategory _category = ExploreCategory.all;
  List<PackageItem> _results = [];
  bool _isLoading = true;
  bool _hasSearched = false;
  int _visibleCount = _pageSize;
  int _requestSeq = 0;
  Timer? _searchDebounce;

  @override
  void initState() {
    super.initState();
    _loadFeatured();
  }

  @override
  void dispose() {
    _searchDebounce?.cancel();
    _scrollController.dispose();
    _searchController.dispose();
    super.dispose();
  }

  void _onQueryChanged(String value) {
    setState(() {});
    _searchDebounce?.cancel();
    final trimmed = value.trim();
    if (trimmed.isEmpty) {
      _loadFeatured();
      return;
    }
    if (trimmed.length < 2) return;
    _searchDebounce = Timer(const Duration(milliseconds: 350), () {
      if (mounted) _performSearch();
    });
  }

  Future<void> _loadFeatured() async {
    final seq = ++_requestSeq;
    setState(() {
      _isLoading = true;
      _hasSearched = false;
      _visibleCount = _pageSize;
    });

    final repo = ref.read(packageRepositoryProvider);
    final items = await repo.featured(filter: _filter, category: _category);

    if (!mounted || seq != _requestSeq) return;
    setState(() {
      _results = items;
      _visibleCount = _pageSize;
      _isLoading = false;
    });
  }

  Future<void> _performSearch([String? overrideQuery]) async {
    _searchDebounce?.cancel();
    final query = (overrideQuery ?? _searchController.text).trim();
    if (query.isEmpty) {
      await _loadFeatured();
      return;
    }
    if (overrideQuery != null) {
      _searchController.text = query;
    }

    final seq = ++_requestSeq;
    setState(() {
      _isLoading = true;
      _hasSearched = true;
      _visibleCount = _pageSize;
    });

    final repo = ref.read(packageRepositoryProvider);
    final items = await repo.search(query, filter: _filter);

    if (!mounted || seq != _requestSeq) return;
    setState(() {
      _results = items;
      _visibleCount = _pageSize;
      _isLoading = false;
    });
  }

  Future<void> _handleInstall(PackageItem item) async {
    final repo = ref.read(packageRepositoryProvider);
    final ok = await repo.install(item);
    if (!mounted) return;
    if (ok) {
      setState(() {
        _results = _results
            .map((e) => e.id == item.id ? e.copyWith(isInstalled: true) : e)
            .toList();
      });
    }
    showAppToast(
      context,
      ok
          ? 'Installed ${item.name} (${item.source.label})'
          : 'Failed to install ${item.name}. Check logs.',
    );
  }

  Future<void> _handleRemove(PackageItem item) async {
    final repo = ref.read(packageRepositoryProvider);
    final confirmed = await confirmPackageRemoval(context, repo, item);
    if (!confirmed) return;

    final ok = await repo.remove(item);
    if (!mounted) return;
    if (ok) {
      setState(() {
        _results = _results
            .map((e) => e.id == item.id ? e.copyWith(isInstalled: false) : e)
            .toList();
      });
    }
    showAppToast(
      context,
      ok
          ? 'Removed ${item.name}'
          : 'Failed to remove ${item.name}. Check logs.',
    );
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

    final visibleResults = _results.take(_visibleCount).toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(28, 22, 28, 0),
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
                      onChanged: _onQueryChanged,
                      onSubmitted: (_) => _performSearch(),
                      onClear: _loadFeatured,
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
                      } else {
                        _loadFeatured();
                      }
                    },
                  ),
                ],
              ),
              if (!_hasSearched) ...[
                const SizedBox(height: 12),
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: ExploreCategory.values.map((cat) {
                      final selected = cat == _category;
                      return Padding(
                        padding: const EdgeInsets.only(right: 8),
                        child: ChoiceChip(
                          label: Text(cat.label),
                          selected: selected,
                          onSelected: (_) {
                            setState(() => _category = cat);
                            _loadFeatured();
                          },
                        ),
                      );
                    }).toList(),
                  ),
                ),
              ],
              const SizedBox(height: 16),
            ],
          ),
        ),
        Expanded(
          child: _isLoading
              ? const Center(child: CircularProgressIndicator())
              : _results.isEmpty
                  ? Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 28),
                      child: EmptyStateView(
                        icon: Icons.search_off_rounded,
                        title: _hasSearched
                            ? 'No packages found'
                            : 'No featured packages available',
                        subtitle: _hasSearched
                            ? 'No results matched "${_searchController.text.trim()}".'
                            : 'Try another category or source filter, or search above.',
                      ),
                    )
                  : LayoutBuilder(
                      builder: (context, constraints) {
                        final cols = constraints.maxWidth >= 900
                            ? 3
                            : constraints.maxWidth >= 560
                                ? 2
                                : 1;
                        final hasMore = visibleResults.length < _results.length;
                        final remaining =
                            _results.length - visibleResults.length;
                        final nextBatch = remaining < _pageSize
                            ? remaining
                            : _pageSize;
                        return Scrollbar(
                          controller: _scrollController,
                          child: CustomScrollView(
                            controller: _scrollController,
                            slivers: [
                              SliverPadding(
                                padding:
                                    const EdgeInsets.fromLTRB(28, 0, 28, 18),
                                sliver: SliverGrid(
                                  gridDelegate:
                                      SliverGridDelegateWithFixedCrossAxisCount(
                                    crossAxisCount: cols,
                                    crossAxisSpacing: 14,
                                    mainAxisSpacing: 14,
                                    mainAxisExtent: 158,
                                  ),
                                  delegate: SliverChildBuilderDelegate(
                                    (context, index) {
                                      final item = visibleResults[index];
                                      return PackageCard(
                                        item: item,
                                        isBusy: isBusy,
                                        onInstall: () => _handleInstall(item),
                                        onRemove: () => _handleRemove(item),
                                      );
                                    },
                                    childCount: visibleResults.length,
                                  ),
                                ),
                              ),
                              if (hasMore)
                                SliverToBoxAdapter(
                                  child: Padding(
                                    padding:
                                        const EdgeInsets.fromLTRB(28, 0, 28, 24),
                                    child: Center(
                                      child: AppButton(
                                        label:
                                            'Load More ($nextBatch of $remaining remaining)',
                                        icon: Icons.expand_more_rounded,
                                        variant: AppButtonVariant.tonal,
                                        isPill: true,
                                        onPressed: () {
                                          setState(() {
                                            _visibleCount =
                                                (_visibleCount + _pageSize)
                                                    .clamp(0, _results.length);
                                          });
                                        },
                                      ),
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        );
                      },
                    ),
        ),
      ],
    );
  }
}
