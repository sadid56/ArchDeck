import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/models/package_item.dart';
import '../../core/services/shell_service.dart';
import '../../shared/widgets/empty_state_view.dart';
import '../../shared/widgets/package_card.dart';
import '../explore/package_repository.dart';

class InstalledScreen extends ConsumerStatefulWidget {
  const InstalledScreen({super.key});

  @override
  ConsumerState<InstalledScreen> createState() => _InstalledScreenState();
}

class _InstalledScreenState extends ConsumerState<InstalledScreen> {
  final TextEditingController _filterController = TextEditingController();
  PackageSource? _selectedSource;
  List<PackageItem> _allInstalled = [];
  final Set<String> _selectedIds = {};
  bool _isLoading = true;
  bool _bulkMode = false;

  @override
  void initState() {
    super.initState();
    _loadInstalled();
  }

  @override
  void dispose() {
    _filterController.dispose();
    super.dispose();
  }

  Future<void> _loadInstalled() async {
    setState(() => _isLoading = true);
    final repo = ref.read(packageRepositoryProvider);
    final items = await repo.listAllInstalled();
    if (!mounted) return;
    setState(() {
      _allInstalled = items;
      _selectedIds.clear();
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
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Remove ${item.name}?'),
        content: Text(
          'This will uninstall ${item.name} (${item.source.label}) from your system.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Remove'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;

    final repo = ref.read(packageRepositoryProvider);
    await repo.remove(item);
    await _loadInstalled();
  }

  Future<void> _removeSelected() async {
    final targets =
        _allInstalled.where((e) => _selectedIds.contains(e.id)).toList();
    if (targets.isEmpty) return;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Remove ${targets.length} packages?'),
        content: Text(
          'Selected: ${targets.map((e) => e.name).take(6).join(', ')}'
          '${targets.length > 6 ? ' and ${targets.length - 6} more' : ''}.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Uninstall All'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;

    final repo = ref.read(packageRepositoryProvider);
    for (final item in targets) {
      await repo.remove(item);
    }
    setState(() => _bulkMode = false);
    await _loadInstalled();
  }

  @override
  Widget build(BuildContext context) {
    final isBusy = ref.watch(shellServiceProvider.select((s) => s.isRunning));
    final scheme = Theme.of(context).colorScheme;
    final items = _filteredItems;

    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 20, 24, 16),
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
                      .titleLarge
                      ?.copyWith(fontWeight: FontWeight.w700),
                ),
              ),
              if (_bulkMode && _selectedIds.isNotEmpty) ...[
                FilledButton.icon(
                  onPressed: isBusy ? null : _removeSelected,
                  icon: const Icon(Icons.delete_outline_rounded, size: 18),
                  label: Text('Remove (${_selectedIds.length})'),
                  style: FilledButton.styleFrom(
                    backgroundColor: scheme.error,
                    foregroundColor: scheme.onError,
                  ),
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
              FilledButton.tonalIcon(
                onPressed: items.isEmpty && !_bulkMode
                    ? null
                    : () {
                        setState(() {
                          _bulkMode = !_bulkMode;
                          _selectedIds.clear();
                        });
                      },
                icon: Icon(
                  _bulkMode
                      ? Icons.close_rounded
                      : Icons.check_box_outlined,
                  size: 18,
                ),
                label: Text(_bulkMode ? 'Done' : 'Select'),
              ),
              const SizedBox(width: 8),
              IconButton.filledTonal(
                tooltip: 'Refresh Installed List',
                onPressed: _isLoading ? null : _loadInstalled,
                icon: const Icon(Icons.refresh_rounded, size: 20),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: Container(
                  height: 46,
                  decoration: BoxDecoration(
                    color: scheme.surfaceContainerHigh,
                    borderRadius: BorderRadius.circular(24),
                  ),
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: Row(
                    children: [
                      Icon(Icons.search_rounded,
                          size: 20, color: scheme.onSurfaceVariant),
                      const SizedBox(width: 12),
                      Expanded(
                        child: TextField(
                          controller: _filterController,
                          onChanged: (_) => setState(() {}),
                          decoration: const InputDecoration(
                            hintText: 'Filter installed packages...',
                            border: InputBorder.none,
                            enabledBorder: InputBorder.none,
                            focusedBorder: InputBorder.none,
                            filled: false,
                            contentPadding: EdgeInsets.zero,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Container(
                height: 46,
                padding: const EdgeInsets.symmetric(horizontal: 14),
                decoration: BoxDecoration(
                  color: scheme.surfaceContainerHigh,
                  borderRadius: BorderRadius.circular(24),
                ),
                child: DropdownButtonHideUnderline(
                  child: DropdownButton<PackageSource?>(
                    value: _selectedSource,
                    borderRadius: BorderRadius.circular(14),
                    icon: Icon(Icons.expand_more_rounded,
                        color: scheme.onSurfaceVariant),
                    items: [
                      DropdownMenuItem<PackageSource?>(
                        value: null,
                        child: Text('All (${_allInstalled.length})'),
                      ),
                      ...PackageSource.values.map((source) {
                        final count = _allInstalled
                            .where((e) => e.source == source)
                            .length;
                        return DropdownMenuItem<PackageSource?>(
                          value: source,
                          child: Text('${source.label} ($count)'),
                        );
                      }),
                    ],
                    onChanged: (val) => setState(() => _selectedSource = val),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Expanded(
            child: _isLoading
                ? const Center(child: CircularProgressIndicator())
                : items.isEmpty
                    ? const EmptyStateView(
                        icon: Icons.inventory_2_outlined,
                        title: 'No installed packages',
                        subtitle:
                            'No installed packages match the current filter.',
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
                              mainAxisExtent: 196,
                            ),
                            itemCount: items.length,
                            itemBuilder: (context, index) {
                              final item = items[index];
                              return PackageCard(
                                item: item,
                                isBusy: isBusy,
                                isSelected: _selectedIds.contains(item.id),
                                onSelectChanged: _bulkMode
                                    ? (val) {
                                        setState(() {
                                          if (val) {
                                            _selectedIds.add(item.id);
                                          } else {
                                            _selectedIds.remove(item.id);
                                          }
                                        });
                                      }
                                    : null,
                                onRemove: () => _removeSingle(item),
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
