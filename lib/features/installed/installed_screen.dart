import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/models/package_item.dart';
import '../../core/services/shell_service.dart';
import '../../shared/widgets/app_button.dart';
import '../../shared/widgets/app_search_field.dart';
import '../../shared/widgets/empty_state_view.dart';
import '../../shared/widgets/package_card.dart';
import '../../shared/widgets/removal_risk_dialog.dart';
import '../../shared/widgets/source_filter_dropdown.dart';
import '../explore/package_repository.dart';

class InstalledScreen extends ConsumerStatefulWidget {
  const InstalledScreen({super.key});

  @override
  ConsumerState<InstalledScreen> createState() => _InstalledScreenState();
}

class _InstalledScreenState extends ConsumerState<InstalledScreen> {
  static const int _pageSize = 20;

  final TextEditingController _filterController = TextEditingController();
  final ScrollController _scrollController = ScrollController();
  PackageSource? _selectedSource;
  List<PackageItem> _allInstalled = [];
  final Set<String> _selectedIds = {};
  bool _isLoading = true;
  bool _bulkMode = false;
  int _visibleCount = _pageSize;

  @override
  void initState() {
    super.initState();
    _loadInstalled();
  }

  @override
  void dispose() {
    _scrollController.dispose();
    _filterController.dispose();
    super.dispose();
  }

  Future<void> _loadInstalled() async {
    setState(() {
      _isLoading = true;
      _visibleCount = _pageSize;
    });
    final repo = ref.read(packageRepositoryProvider);
    final items = await repo.listAllInstalled();
    if (!mounted) return;
    setState(() {
      _allInstalled = items;
      _selectedIds.clear();
      _visibleCount = _pageSize;
      _isLoading = false;
    });
  }

  List<PackageItem> get _filteredItems {
    final q = _filterController.text.trim().toLowerCase();
    return _allInstalled.where((item) {
      if (_selectedSource != null && item.source != _selectedSource) {
        return false;
      }
      if (q.isNotEmpty) {
        return item.name.toLowerCase().contains(q) ||
            item.description.toLowerCase().contains(q) ||
            item.id.toLowerCase().contains(q);
      }
      return true;
    }).toList();
  }

  Future<void> _removeSingle(PackageItem item) async {
    final repo = ref.read(packageRepositoryProvider);
    final confirmed = await confirmPackageRemoval(context, repo, item);
    if (!confirmed) return;

    final ok = await repo.remove(item);
    if (!mounted) return;
    if (ok) {
      setState(() {
        _allInstalled = _allInstalled.where((e) => e.id != item.id).toList();
        _selectedIds.remove(item.id);
      });
    }
  }

  Future<void> _removeSelected() async {
    final targets =
        _allInstalled.where((e) => _selectedIds.contains(e.id)).toList();
    if (targets.isEmpty) return;

    final repo = ref.read(packageRepositoryProvider);
    final confirmed = await confirmBulkPackageRemoval(context, repo, targets);
    if (!confirmed) return;

    final removedIds = <String>{};
    for (final item in targets) {
      final ok = await repo.remove(item);
      if (ok) removedIds.add(item.id);
    }
    if (!mounted) return;
    setState(() {
      _allInstalled =
          _allInstalled.where((e) => !removedIds.contains(e.id)).toList();
      _selectedIds.removeAll(removedIds);
      _bulkMode = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final isBusy = ref.watch(shellServiceProvider.select((s) => s.isRunning));
    final backends = ref.watch(availableBackendsProvider).valueOrNull;
    final scheme = Theme.of(context).colorScheme;
    final items = _filteredItems;

    final visibleSources = <PackageSource>[
      if ((backends?.hasPacman ?? false) ||
          _allInstalled.any((e) => e.source == PackageSource.pacman))
        PackageSource.pacman,
      if ((backends?.hasPacman ?? false) ||
          (backends?.hasAnyAurHelper ?? false) ||
          _allInstalled.any((e) => e.source == PackageSource.aur))
        PackageSource.aur,
      if ((backends?.hasChaoticAur ?? false) ||
          _allInstalled.any((e) => e.source == PackageSource.chaoticAur))
        PackageSource.chaoticAur,
      if ((backends?.hasFlatpak ?? false) ||
          _allInstalled.any((e) => e.source == PackageSource.flatpak))
        PackageSource.flatpak,
      if ((backends?.hasSnap ?? false) ||
          _allInstalled.any((e) => e.source == PackageSource.snap))
        PackageSource.snap,
      PackageSource.appImage,
      PackageSource.tarball,
    ];

    final effectiveSelected =
        _selectedSource == null || visibleSources.contains(_selectedSource)
            ? _selectedSource
            : null;

    final visibleItems = items.take(_visibleCount).toList();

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
              Expanded(
                child: Text(
                  'Installed',
                  style: Theme.of(context)
                      .textTheme
                      .headlineSmall
                      ?.copyWith(fontWeight: FontWeight.w700),
                ),
              ),
              if (_bulkMode && _selectedIds.isNotEmpty) ...[
                AppButton(
                  label: 'Remove (${_selectedIds.length})',
                  icon: Icons.delete_outline_rounded,
                  variant: AppButtonVariant.destructive,
                  isPill: true,
                  onPressed: isBusy ? null : _removeSelected,
                ),
                const SizedBox(width: 8),
              ],
              if (_bulkMode && items.isNotEmpty) ...[
                TextButton(
                  onPressed: () {
                    setState(() {
                      if (_selectedIds.length == items.length) {
                        _selectedIds.clear();
                      } else {
                        _selectedIds
                          ..clear()
                          ..addAll(items.map((e) => e.id));
                      }
                    });
                  },
                  child: Text(
                    _selectedIds.length == items.length
                        ? 'Deselect All'
                        : 'Select All',
                  ),
                ),
                const SizedBox(width: 4),
              ],
              if (items.isNotEmpty || _bulkMode) ...[
                AppButton(
                  label: _bulkMode ? 'Done' : 'Select',
                  icon: _bulkMode
                      ? Icons.close_rounded
                      : Icons.check_box_outlined,
                  variant: AppButtonVariant.tonal,
                  isPill: true,
                  onPressed: () {
                    setState(() {
                      _bulkMode = !_bulkMode;
                      _selectedIds.clear();
                    });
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
                onPressed: _loadInstalled,
              ),
            ],
          ),
          const SizedBox(height: 18),
          Row(
            children: [
              Expanded(
                child: AppSearchField(
                  controller: _filterController,
                  height: 48,
                  hintText: 'Search installed...',
                  onChanged: (_) => setState(() => _visibleCount = _pageSize),
                  onClear: () => setState(() => _visibleCount = _pageSize),
                ),
              ),
              const SizedBox(width: 12),
              SourceFilterDropdown<PackageSource?>(
                height: 48,
                value: effectiveSelected,
                options: [
                  SourceFilterOption<PackageSource?>(
                    value: null,
                    label: _allInstalled.isEmpty
                        ? 'All Sources'
                        : 'All (${_allInstalled.length})',
                    icon: Icons.apps_rounded,
                  ),
                  ...visibleSources.map((source) {
                    final count = _allInstalled
                        .where((e) => e.source == source)
                        .length;
                    return SourceFilterOption<PackageSource?>(
                      value: source,
                      label: count > 0
                          ? '${source.label} ($count)'
                          : source.label,
                      icon: source.icon,
                    );
                  }),
                ],
                onChanged: (val) => setState(() {
                  _selectedSource = val;
                  _visibleCount = _pageSize;
                }),
              ),
            ],
          ),
          const SizedBox(height: 16),
            ],
          ),
        ),
        Expanded(
          child: _isLoading
              ? const Center(child: CircularProgressIndicator())
              : items.isEmpty
                  ? const Padding(
                      padding: EdgeInsets.symmetric(horizontal: 28),
                      child: EmptyStateView(
                        icon: Icons.inventory_2_outlined,
                        title: 'No installed packages',
                        subtitle:
                            'No installed packages match the current filter.',
                      ),
                    )
                  : LayoutBuilder(
                      builder: (context, constraints) {
                        final cols = constraints.maxWidth >= 900
                            ? 3
                            : constraints.maxWidth >= 560
                                ? 2
                                : 1;
                        final hasMore = visibleItems.length < items.length;
                        final remaining = items.length - visibleItems.length;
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
                                      final item = visibleItems[index];
                                      return PackageCard(
                                        item: item,
                                        isBusy: isBusy,
                                        showInstalledBadge: false,
                                        isSelected:
                                            _selectedIds.contains(item.id),
                                        onSelectChanged: _bulkMode
                                            ? (val) {
                                                setState(() {
                                                  if (val) {
                                                    _selectedIds.add(item.id);
                                                  } else {
                                                    _selectedIds
                                                        .remove(item.id);
                                                  }
                                                });
                                              }
                                            : null,
                                        onRemove: () => _removeSingle(item),
                                      );
                                    },
                                    childCount: visibleItems.length,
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
                                                    .clamp(0, items.length);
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
