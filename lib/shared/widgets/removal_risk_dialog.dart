import 'package:flutter/material.dart';

import '../../core/models/package_item.dart';
import '../../features/explore/package_repository.dart';

/// Runs a pre-uninstall dependency/conflict risk check for [item] and displays
/// a clear confirmation dialog before proceeding.
Future<bool> confirmPackageRemoval(
  BuildContext context,
  PackageRepository repo,
  PackageItem item,
) async {
  final report = await repo.checkRemovalRisk(item);
  if (!context.mounted) return false;

  final result = await showDialog<bool>(
    context: context,
    builder: (ctx) {
      final scheme = Theme.of(ctx).colorScheme;
      final (icon, accentColor, badgeText) = switch (report.level) {
        RemovalRiskLevel.high => (
            Icons.warning_amber_rounded,
            scheme.error,
            report.isCoreSystem ? 'CRITICAL RISK' : 'DEPENDENCY CONFLICT',
          ),
        RemovalRiskLevel.medium => (
            Icons.info_outline_rounded,
            Colors.orange,
            'OPTIONAL DEPENDENCY',
          ),
        RemovalRiskLevel.low => (
            Icons.verified_user_outlined,
            Colors.green,
            'SAFE TO REMOVE',
          ),
      };

      return AlertDialog(
        title: Row(
          children: [
            Icon(icon, color: accentColor),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                'Remove ${item.name}?',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
        content: SizedBox(
          width: 460,
          child: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: accentColor.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    badgeText,
                    style: Theme.of(ctx).textTheme.labelSmall?.copyWith(
                          color: accentColor,
                          fontWeight: FontWeight.w700,
                        ),
                  ),
                ),
                const SizedBox(height: 12),
                if (report.level == RemovalRiskLevel.low)
                  Text(
                    'No other installed packages depend on ${item.name} (${item.source.label}).',
                  )
                else if (report.isCoreSystem)
                  Text(
                    'Warning: ${item.name} is a core system package or required by one. Removing it may break your system or desktop environment.',
                    style: TextStyle(color: scheme.error),
                  )
                else if (report.requiredBy.isNotEmpty)
                  Text(
                    'Removing ${item.name} conflicts with ${report.requiredBy.length} installed package(s) that require it:',
                    style: TextStyle(color: scheme.error),
                  )
                else
                  Text(
                    '${item.name} is an optional dependency for ${report.optionalFor.length} package(s):',
                  ),
                if (report.requiredBy.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  Text(
                    'Required By:',
                    style: Theme.of(ctx)
                        .textTheme
                        .labelMedium
                        ?.copyWith(fontWeight: FontWeight.w600),
                  ),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: report.requiredBy
                        .take(16)
                        .map(
                          (pkg) => Chip(
                            label: Text(pkg),
                            visualDensity: VisualDensity.compact,
                            side: BorderSide.none,
                            backgroundColor:
                                scheme.errorContainer.withValues(alpha: 0.55),
                          ),
                        )
                        .toList(),
                  ),
                  if (report.requiredBy.length > 16)
                    Padding(
                      padding: const EdgeInsets.only(top: 6),
                      child: Text(
                        '+ ${report.requiredBy.length - 16} more packages',
                        style: Theme.of(ctx).textTheme.bodySmall,
                      ),
                    ),
                ],
                if (report.optionalFor.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  Text(
                    'Optional For:',
                    style: Theme.of(ctx)
                        .textTheme
                        .labelMedium
                        ?.copyWith(fontWeight: FontWeight.w600),
                  ),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: report.optionalFor
                        .take(12)
                        .map(
                          (pkg) => Chip(
                            label: Text(pkg),
                            visualDensity: VisualDensity.compact,
                            side: BorderSide.none,
                          ),
                        )
                        .toList(),
                  ),
                ],
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: report.level == RemovalRiskLevel.high
                ? FilledButton.styleFrom(
                    backgroundColor: scheme.error,
                    foregroundColor: scheme.onError,
                  )
                : null,
            onPressed: () => Navigator.of(ctx).pop(true),
            child: Text(
              report.level == RemovalRiskLevel.high
                  ? 'Remove Anyway'
                  : 'Remove',
            ),
          ),
        ],
      );
    },
  );

  return result == true;
}

/// Runs dependency risk checks across [targets] for bulk uninstall.
Future<bool> confirmBulkPackageRemoval(
  BuildContext context,
  PackageRepository repo,
  List<PackageItem> targets,
) async {
  final reports = await Future.wait(targets.map(repo.checkRemovalRisk));
  if (!context.mounted) return false;

  final conflicts = <String, List<String>>{};
  var hasCritical = false;
  for (var i = 0; i < targets.length; i++) {
    final r = reports[i];
    if (r.isCoreSystem) hasCritical = true;
    if (r.requiredBy.isNotEmpty) {
      conflicts[targets[i].name] = r.requiredBy;
    }
  }

  final hasHighRisk = hasCritical || conflicts.isNotEmpty;

  final result = await showDialog<bool>(
    context: context,
    builder: (ctx) {
      final scheme = Theme.of(ctx).colorScheme;
      return AlertDialog(
        title: Row(
          children: [
            Icon(
              hasHighRisk
                  ? Icons.warning_amber_rounded
                  : Icons.verified_user_outlined,
              color: hasHighRisk ? scheme.error : Colors.green,
            ),
            const SizedBox(width: 10),
            Expanded(child: Text('Remove ${targets.length} packages?')),
          ],
        ),
        content: SizedBox(
          width: 460,
          child: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  'Selected: ${targets.map((e) => e.name).take(6).join(', ')}'
                  '${targets.length > 6 ? ' and ${targets.length - 6} more' : ''}.',
                ),
                const SizedBox(height: 12),
                if (!hasHighRisk)
                  const Text(
                    'Risk check passed: no reverse dependency conflicts detected.',
                  )
                else ...[
                  Text(
                    hasCritical
                        ? 'Critical warning: one or more selected packages are core system packages.'
                        : 'Dependency conflicts detected for ${conflicts.length} package(s):',
                    style: TextStyle(color: scheme.error),
                  ),
                  const SizedBox(height: 8),
                  ...conflicts.entries.take(8).map(
                        (e) => Padding(
                          padding: const EdgeInsets.only(bottom: 4),
                          child: Text(
                            '• ${e.key} → required by ${e.value.take(4).join(', ')}'
                            '${e.value.length > 4 ? ' (+${e.value.length - 4})' : ''}',
                            style: Theme.of(ctx).textTheme.bodySmall,
                          ),
                        ),
                      ),
                ],
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: hasHighRisk
                ? FilledButton.styleFrom(
                    backgroundColor: scheme.error,
                    foregroundColor: scheme.onError,
                  )
                : null,
            onPressed: () => Navigator.of(ctx).pop(true),
            child: Text(hasHighRisk ? 'Uninstall Anyway' : 'Uninstall All'),
          ),
        ],
      );
    },
  );

  return result == true;
}
