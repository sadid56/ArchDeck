import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/models/package_item.dart';
import 'local_icon_image.dart';

class PackageCard extends StatelessWidget {
  const PackageCard({
    super.key,
    required this.item,
    required this.isBusy,
    this.onInstall,
    this.onRemove,
    this.isSelected = false,
    this.onSelectChanged,
  });

  final PackageItem item;
  final bool isBusy;
  final VoidCallback? onInstall;
  final VoidCallback? onRemove;
  final bool isSelected;
  final ValueChanged<bool>? onSelectChanged;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final badgeColor = item.source.badgeColor(scheme);

    return Card(
      clipBehavior: Clip.antiAlias,
      color: isSelected
          ? scheme.secondaryContainer.withValues(alpha: 0.45)
          : scheme.surfaceContainerLow,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: isSelected
            ? BorderSide(color: scheme.primary, width: 1.5)
            : BorderSide.none,
      ),
      child: InkWell(
        onTap: () => _showDetailsDialog(context),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (onSelectChanged != null) ...[
                    Checkbox(
                      value: isSelected,
                      onChanged: (v) => onSelectChanged?.call(v ?? false),
                      visualDensity: VisualDensity.compact,
                    ),
                    const SizedBox(width: 4),
                  ],
                  _buildIcon(scheme, badgeColor),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                item.name,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: Theme.of(context)
                                    .textTheme
                                    .titleMedium
                                    ?.copyWith(fontWeight: FontWeight.w600),
                              ),
                            ),
                            const SizedBox(width: 8),
                            _SourceBadge(
                              label: item.source.label,
                              color: badgeColor,
                            ),
                          ],
                        ),
                        const SizedBox(height: 4),
                        Row(
                          children: [
                            Flexible(
                              child: Text(
                                item.version.isNotEmpty
                                    ? item.version
                                    : 'latest',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: Theme.of(context)
                                    .textTheme
                                    .labelMedium
                                    ?.copyWith(color: scheme.onSurfaceVariant),
                              ),
                            ),
                            if (item.repository != null &&
                                item.repository!.isNotEmpty) ...[
                              Text(
                                ' · ${item.repository}',
                                style: Theme.of(context)
                                    .textTheme
                                    .labelSmall
                                    ?.copyWith(color: scheme.onSurfaceVariant),
                              ),
                            ],
                            if (item.votes != null) ...[
                              const SizedBox(width: 8),
                              Icon(Icons.thumb_up_alt_outlined,
                                  size: 12, color: scheme.onSurfaceVariant),
                              const SizedBox(width: 3),
                              Text(
                                '${item.votes}',
                                style: Theme.of(context)
                                    .textTheme
                                    .labelSmall
                                    ?.copyWith(color: scheme.onSurfaceVariant),
                              ),
                            ],
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Text(
                item.description.isNotEmpty
                    ? item.description
                    : 'No description available.',
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
              ),
              const Spacer(),
              const SizedBox(height: 12),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  if (item.isInstalled) ...[
                    Chip(
                      avatar: Icon(Icons.check_circle_rounded,
                          size: 16, color: scheme.primary),
                      label: const Text('Installed'),
                      visualDensity: VisualDensity.compact,
                      side: BorderSide.none,
                      backgroundColor:
                          scheme.primaryContainer.withValues(alpha: 0.45),
                    ),
                    const Spacer(),
                    if (onRemove != null)
                      OutlinedButton.icon(
                        onPressed: isBusy ? null : onRemove,
                        icon: const Icon(Icons.delete_outline_rounded, size: 18),
                        label: const Text('Remove'),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: scheme.error,
                          side: BorderSide(
                            color: scheme.error.withValues(alpha: 0.5),
                          ),
                        ),
                      ),
                  ] else if (onInstall != null) ...[
                    FilledButton.icon(
                      onPressed: isBusy ? null : onInstall,
                      icon: const Icon(Icons.download_rounded, size: 18),
                      label: const Text('Install'),
                    ),
                  ],
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildIcon(ColorScheme scheme, Color badgeColor) {
    final widget = buildLocalIconWidget(item.iconPath, width: 40, height: 40);
    return widget ?? _fallbackIcon(badgeColor);
  }

  Widget _fallbackIcon(Color badgeColor) {
    return Container(
      width: 40,
      height: 40,
      decoration: BoxDecoration(
        color: badgeColor.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Icon(item.source.icon, color: badgeColor, size: 22),
    );
  }

  void _showDetailsDialog(BuildContext context) {
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Row(
          children: [
            Expanded(child: Text(item.name)),
            _SourceBadge(
              label: item.source.label,
              color: item.source.badgeColor(Theme.of(ctx).colorScheme),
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
                Text(
                  item.description.isNotEmpty
                      ? item.description
                      : 'No description available.',
                ),
                const SizedBox(height: 16),
                _detailRow('Package ID', item.id),
                _detailRow('Version', item.version),
                if (item.repository != null)
                  _detailRow('Repository', item.repository!),
                if (item.maintainer != null)
                  _detailRow('Maintainer', item.maintainer!),
                if (item.installedSize != null)
                  _detailRow('Installed Size', item.installedSize!),
                if (item.execPath != null)
                  _detailRow('Executable', item.execPath!),
                if (item.desktopFilePath != null)
                  _detailRow('Desktop Entry', item.desktopFilePath!),
                if (item.githubRepo != null)
                  _detailRow('GitHub Repo', item.githubRepo!),
                if (item.url != null && item.url!.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  TextButton.icon(
                    onPressed: () => launchUrl(Uri.parse(item.url!)),
                    icon: const Icon(Icons.open_in_new_rounded, size: 16),
                    label: Text(item.url!),
                  ),
                ],
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Close'),
          ),
        ],
      ),
    );
  }

  Widget _detailRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 120,
            child: Text(
              label,
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
          ),
          Expanded(child: SelectableText(value)),
        ],
      ),
    );
  }
}

class _SourceBadge extends StatelessWidget {
  const _SourceBadge({required this.label, required this.color});
  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        label,
        style: Theme.of(context).textTheme.labelSmall?.copyWith(
              color: color,
              fontWeight: FontWeight.w600,
            ),
      ),
    );
  }
}
