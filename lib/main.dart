import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_svg/flutter_svg.dart';

import 'core/services/settings_service.dart';
import 'core/theme/app_theme.dart';
import 'features/explore/explore_screen.dart';
import 'features/installed/installed_screen.dart';
import 'features/local_installer/local_installer_screen.dart';
import 'features/settings/settings_screen.dart';
import 'features/updates/updates_screen.dart';
import 'features/updates/updates_service.dart';
import 'shared/widgets/live_console_drawer.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const ProviderScope(child: PkgBayApp()));
}

class PkgBayApp extends ConsumerWidget {
  const PkgBayApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(settingsProvider);

    return MaterialApp(
      title: 'PkgBay',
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
      home: const PkgBayShell(),
    );
  }
}

class PkgBayShell extends ConsumerStatefulWidget {
  const PkgBayShell({super.key});

  @override
  ConsumerState<PkgBayShell> createState() => _PkgBayShellState();
}

class _PkgBayShellState extends ConsumerState<PkgBayShell> {
  int _selectedIndex = 0;

  static const _pages = [
    ExploreScreen(),
    InstalledScreen(),
    LocalInstallerScreen(),
    UpdatesScreen(),
    SettingsScreen(),
  ];

  @override
  Widget build(BuildContext context) {
    final updatesCount =
        ref.watch(updatesProvider.select((s) => s.updates.length));
    final width = MediaQuery.sizeOf(context).width;
    final extendedRail = width >= 1120;

    return Scaffold(
      body: Column(
        children: [
          Expanded(
            child: Row(
              children: [
                if (extendedRail)
                  _DesktopSidebar(
                    selectedIndex: _selectedIndex,
                    updatesCount: updatesCount,
                    onSelect: (idx) => setState(() => _selectedIndex = idx),
                  )
                else
                  NavigationRail(
                    selectedIndex: _selectedIndex,
                    extended: false,
                    onDestinationSelected: (idx) =>
                        setState(() => _selectedIndex = idx),
                    leading: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      child: SvgPicture.asset(
                        'assets/icon/pkgbay_icon.svg',
                        width: 26,
                        height: 26,
                      ),
                    ),
                    destinations: [
                      const NavigationRailDestination(
                        icon: Icon(Icons.explore_outlined),
                        selectedIcon: Icon(Icons.explore_rounded),
                        label: Text('Explore'),
                      ),
                      const NavigationRailDestination(
                        icon: Icon(Icons.inventory_2_outlined),
                        selectedIcon: Icon(Icons.inventory_2_rounded),
                        label: Text('Installed'),
                      ),
                      const NavigationRailDestination(
                        icon: Icon(Icons.drive_folder_upload_outlined),
                        selectedIcon: Icon(Icons.drive_folder_upload_rounded),
                        label: Text('Local Installer'),
                      ),
                      NavigationRailDestination(
                        icon: Badge(
                          isLabelVisible: updatesCount > 0,
                          label: Text('$updatesCount'),
                          child: const Icon(Icons.system_update_alt_outlined),
                        ),
                        selectedIcon: Badge(
                          isLabelVisible: updatesCount > 0,
                          label: Text('$updatesCount'),
                          child: const Icon(Icons.system_update_alt_rounded),
                        ),
                        label: const Text('Updates'),
                      ),
                      const NavigationRailDestination(
                        icon: Icon(Icons.settings_outlined),
                        selectedIcon: Icon(Icons.settings_rounded),
                        label: Text('Settings'),
                      ),
                    ],
                  ),
                const VerticalDivider(width: 1),
                Expanded(
                  child: IndexedStack(
                    index: _selectedIndex,
                    children: _pages,
                  ),
                ),
              ],
            ),
          ),
          const LiveConsoleDrawer(),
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
    required this.selectedIndex,
    required this.updatesCount,
    required this.onSelect,
  });

  final int selectedIndex;
  final int updatesCount;
  final ValueChanged<int> onSelect;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final items = [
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
      _NavItemSpec(
        label: 'Updates',
        icon: Icons.system_update_alt_outlined,
        selectedIcon: Icons.system_update_alt_rounded,
        badgeCount: updatesCount,
      ),
      const _NavItemSpec(
        label: 'Settings',
        icon: Icons.settings_outlined,
        selectedIcon: Icons.settings_rounded,
      ),
    ];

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
                  'assets/icon/pkgbay_icon.svg',
                  width: 30,
                  height: 30,
                ),
                const SizedBox(width: 12),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'PkgBay',
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w700,
                            letterSpacing: -0.2,
                          ),
                    ),
                    Text(
                      'Arch Package Hub',
                      style: Theme.of(context).textTheme.labelSmall?.copyWith(
                            color: scheme.onSurfaceVariant,
                          ),
                    ),
                  ],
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
          for (var i = 0; i < 3; i++)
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
          for (var i = 3; i < items.length; i++)
            _SidebarTile(
              item: items[i],
              isSelected: selectedIndex == i,
              onTap: () => onSelect(i),
            ),
          const Spacer(),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(
              color: scheme.surfaceContainer,
              borderRadius: BorderRadius.circular(14),
            ),
            child: Row(
              children: [
                Icon(Icons.shield_outlined, size: 16, color: scheme.primary),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'Polkit & -Syu Safe',
                    style: Theme.of(context).textTheme.labelMedium?.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                  ),
                ),
              ],
            ),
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
