import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_svg/flutter_svg.dart';

import 'core/services/desktop_integration_service.dart';
import 'core/services/settings_service.dart';
import 'core/services/shell_service.dart';
import 'core/theme/app_theme.dart';
import 'features/error_logs/error_logs_screen.dart';
import 'features/explore/explore_screen.dart';
import 'features/installed/installed_screen.dart';
import 'features/kde_widgets/kde_widgets_service.dart';
import 'features/kde_widgets/widgets_screen.dart';
import 'features/local_installer/local_installer_screen.dart';
import 'features/maintenance/maintenance_screen.dart';
import 'features/security/security_screen.dart';
import 'features/settings/settings_screen.dart';
import 'features/updates/updates_screen.dart';
import 'features/updates/updates_service.dart';
import 'shared/widgets/task_progress_modal.dart';

void main(List<String> args) {
  WidgetsFlutterBinding.ensureInitialized();
  final startMinimized = args.contains('--minimized');
  runApp(ProviderScope(child: ArchDeckApp(startMinimized: startMinimized)));
}

class ArchDeckApp extends ConsumerWidget {
  const ArchDeckApp({super.key, this.startMinimized = false});

  final bool startMinimized;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(settingsProvider);

    return MaterialApp(
      title: 'ArchDeck',
      debugShowCheckedModeBanner: false,
      themeMode: settings.themeMode,
      theme: AppTheme.buildTheme(
        brightness: Brightness.light,
        seedColor: settings.seedColor,
      ),
      darkTheme: AppTheme.buildTheme(
        brightness: Brightness.dark,
        seedColor: settings.seedColor,
      ),
      home: ArchDeckShell(startMinimized: startMinimized),
    );
  }
}

class ArchDeckShell extends ConsumerStatefulWidget {
  const ArchDeckShell({super.key, this.startMinimized = false});

  final bool startMinimized;

  @override
  ConsumerState<ArchDeckShell> createState() => _ArchDeckShellState();
}

class _ArchDeckShellState extends ConsumerState<ArchDeckShell> {
  int _selectedIndex = 0;
  bool _taskModalOpen = false;
  final Set<String> _visitedPages = {'explore'};

  @override
  void initState() {
    super.initState();
    Future.microtask(() async {
      final desktop = ref.read(desktopIntegrationProvider);
      final updates = ref.read(updatesProvider.notifier);
      final settings = ref.read(settingsProvider);

      await desktop.init(
        startMinimized: widget.startMinimized,
        onShowUpdatesTab: () {
          if (!mounted) return;
          final hasKde = ref.read(isKdeEnvironmentProvider).valueOrNull ?? false;
          setState(() {
            _visitedPages.add('updates');
            _selectedIndex = hasKde ? 4 : 3;
          });
        },
        onCheckUpdates: () => updates.checkAll(notifyIfUpdates: true),
      );
      updates.configureBackgroundChecks(settings);
    });
  }

  @override
  Widget build(BuildContext context) {
    ref.listen<AppSettings>(settingsProvider, (prev, next) {
      final updatesCount = ref.read(updatesProvider).updates.length;
      ref
          .read(desktopIntegrationProvider)
          .applySettings(next, updateCount: updatesCount);
      ref.read(updatesProvider.notifier).configureBackgroundChecks(next);
    });

    ref.listen<ConsoleState>(shellServiceProvider, (prev, next) {
      if (prev?.isRunning != true && next.isRunning && !_taskModalOpen) {
        _taskModalOpen = true;
        showDialog<void>(
          context: context,
          barrierDismissible: false,
          builder: (_) => const TaskProgressModal(),
        ).whenComplete(() {
          if (mounted) _taskModalOpen = false;
        });
      }
    });

    final updatesCount =
        ref.watch(updatesProvider.select((s) => s.updates.length));
    final hasKde = ref.watch(isKdeEnvironmentProvider).valueOrNull ?? false;

    final pageSpecs = <(String, Widget)>[
      ('explore', const ExploreScreen()),
      ('installed', const InstalledScreen()),
      ('local', const LocalInstallerScreen()),
      if (hasKde) ('widgets', const WidgetsScreen()),
      ('updates', const UpdatesScreen()),
      ('maintenance', const MaintenanceScreen()),
      ('security', const SecurityScreen()),
      ('logs', const ErrorLogsScreen()),
      ('settings', const SettingsScreen()),
    ];

    final navItems = [
      const _NavItemSpec(
        label: 'Explore',
        icon: Icons.explore_outlined,
        selectedIcon: Icons.explore_rounded,
      ),
      const _NavItemSpec(
        label: 'Installed',
        icon: Icons.inventory_2_outlined,
        selectedIcon: Icons.inventory_2_rounded,
      ),
      const _NavItemSpec(
        label: 'Local Installer',
        icon: Icons.drive_folder_upload_outlined,
        selectedIcon: Icons.drive_folder_upload_rounded,
      ),
      if (hasKde)
        const _NavItemSpec(
          label: 'Widgets',
          icon: Icons.extension_outlined,
          selectedIcon: Icons.extension_rounded,
        ),
      _NavItemSpec(
        label: 'Updates',
        icon: Icons.system_update_alt_outlined,
        selectedIcon: Icons.system_update_alt_rounded,
        badgeCount: updatesCount,
      ),
      const _NavItemSpec(
        label: 'Maintenance',
        icon: Icons.cleaning_services_outlined,
        selectedIcon: Icons.cleaning_services_rounded,
      ),
      const _NavItemSpec(
        label: 'Security',
        icon: Icons.shield_outlined,
        selectedIcon: Icons.shield_rounded,
      ),
      const _NavItemSpec(
        label: 'Error Logs',
        icon: Icons.receipt_long_outlined,
        selectedIcon: Icons.receipt_long_rounded,
      ),
      const _NavItemSpec(
        label: 'Settings',
        icon: Icons.settings_outlined,
        selectedIcon: Icons.settings_rounded,
      ),
    ];

    final safeIndex = _selectedIndex.clamp(0, pageSpecs.length - 1);
    _visitedPages.add(pageSpecs[safeIndex].$1);
    final pages = pageSpecs
        .map((spec) => _visitedPages.contains(spec.$1)
            ? spec.$2
            : const SizedBox.shrink())
        .toList();
    final width = MediaQuery.sizeOf(context).width;
    final extendedRail = width >= 1120;

    void selectTab(int idx) {
      setState(() {
        _selectedIndex = idx;
        if (idx >= 0 && idx < pageSpecs.length) {
          _visitedPages.add(pageSpecs[idx].$1);
        }
      });
    }

    return Scaffold(
      body: Row(
        children: [
          if (extendedRail)
            _DesktopSidebar(
              items: navItems,
              selectedIndex: safeIndex,
              onSelect: selectTab,
            )
          else
            NavigationRail(
              selectedIndex: safeIndex,
              extended: false,
              onDestinationSelected: selectTab,
              leading: Padding(
                padding: const EdgeInsets.symmetric(vertical: 14),
                child: SvgPicture.asset(
                  'assets/icon/archdeck_icon.svg',
                  width: 26,
                  height: 26,
                ),
              ),
              destinations: navItems
                  .map(
                    (item) => NavigationRailDestination(
                      icon: item.badgeCount > 0
                          ? Badge(
                              label: Text('${item.badgeCount}'),
                              child: Icon(item.icon),
                            )
                          : Icon(item.icon),
                      selectedIcon: item.badgeCount > 0
                          ? Badge(
                              label: Text('${item.badgeCount}'),
                              child: Icon(item.selectedIcon),
                            )
                          : Icon(item.selectedIcon),
                      label: Text(item.label),
                    ),
                  )
                  .toList(),
            ),
          const VerticalDivider(width: 1),
          Expanded(
            child: IndexedStack(
              index: safeIndex,
              children: pages,
            ),
          ),
        ],
      ),
    );
  }
}

class _NavItemSpec {
  const _NavItemSpec({
    required this.label,
    required this.icon,
    required this.selectedIcon,
    this.badgeCount = 0,
  });

  final String label;
  final IconData icon;
  final IconData selectedIcon;
  final int badgeCount;
}

class _DesktopSidebar extends StatelessWidget {
  const _DesktopSidebar({
    required this.items,
    required this.selectedIndex,
    required this.onSelect,
  });

  final List<_NavItemSpec> items;
  final int selectedIndex;
  final ValueChanged<int> onSelect;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final splitIndex = items.length -
        4; // Updates, Maintenance, Error Logs & Settings under SYSTEM

    return Container(
      width: 256,
      color: scheme.surfaceContainerLow,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(10, 4, 10, 22),
            child: Row(
              children: [
                SvgPicture.asset(
                  'assets/icon/archdeck_icon.svg',
                  width: 28,
                  height: 28,
                ),
                const SizedBox(width: 12),
                Text(
                  'ArchDeck',
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                        letterSpacing: -0.2,
                      ),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 0, 14, 8),
            child: Text(
              'DISCOVER & MANAGE',
              style: Theme.of(context).textTheme.labelSmall?.copyWith(
                    color: scheme.onSurfaceVariant.withValues(alpha: 0.75),
                    fontWeight: FontWeight.w600,
                    letterSpacing: 0.8,
                  ),
            ),
          ),
          for (var i = 0; i < splitIndex; i++)
            _SidebarTile(
              item: items[i],
              isSelected: selectedIndex == i,
              onTap: () => onSelect(i),
            ),
          const SizedBox(height: 14),
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 0, 14, 8),
            child: Text(
              'SYSTEM',
              style: Theme.of(context).textTheme.labelSmall?.copyWith(
                    color: scheme.onSurfaceVariant.withValues(alpha: 0.75),
                    fontWeight: FontWeight.w600,
                    letterSpacing: 0.8,
                  ),
            ),
          ),
          for (var i = splitIndex; i < items.length; i++)
            _SidebarTile(
              item: items[i],
              isSelected: selectedIndex == i,
              onTap: () => onSelect(i),
            ),
        ],
      ),
    );
  }
}

class _SidebarTile extends StatelessWidget {
  const _SidebarTile({
    required this.item,
    required this.isSelected,
    required this.onTap,
  });

  final _NavItemSpec item;
  final bool isSelected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final fg = isSelected ? scheme.onSecondaryContainer : scheme.onSurfaceVariant;

    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Material(
        color: isSelected ? scheme.secondaryContainer : Colors.transparent,
        borderRadius: BorderRadius.circular(28),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(28),
          hoverColor: isSelected
              ? scheme.secondaryContainer
              : scheme.onSurface.withValues(alpha: 0.06),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            child: Row(
              children: [
                Icon(
                  isSelected ? item.selectedIcon : item.icon,
                  size: 20,
                  color: fg,
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Text(
                    item.label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                          fontSize: 14,
                          fontWeight:
                              isSelected ? FontWeight.w600 : FontWeight.w500,
                          color: isSelected ? scheme.onSecondaryContainer : fg,
                        ),
                  ),
                ),
                if (item.badgeCount > 0)
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                    decoration: BoxDecoration(
                      color: scheme.primary,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Text(
                      '${item.badgeCount}',
                      style: Theme.of(context).textTheme.labelSmall?.copyWith(
                            color: scheme.onPrimary,
                            fontWeight: FontWeight.w700,
                          ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
