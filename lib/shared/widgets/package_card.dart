import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/models/package_item.dart';
import 'app_button.dart';
import 'local_icon_image.dart';

class PackageCard extends StatelessWidget {
  const PackageCard({
    super.key,
    required this.item,
    required this.isBusy,
    this.onInstall,
    this.onRemove,
    this.onUpdate,
    this.updateVersion,
    this.isSelected = false,
    this.onSelectChanged,
    this.showInstalledBadge = true,
  });

  final PackageItem item;
  final bool isBusy;
  final VoidCallback? onInstall;
  final VoidCallback? onRemove;
  final VoidCallback? onUpdate;
  final String? updateVersion;
  final bool isSelected;
  final ValueChanged<bool>? onSelectChanged;
  final bool showInstalledBadge;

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
          padding: const EdgeInsets.all(14),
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
                  _buildIcon(scheme, badgeColor, size: 42),
                  const Spacer(),
                  _SourceBadge(
                    label: item.source.label,
                    color: badgeColor,
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                item.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context)
                    .textTheme
                    .titleMedium
                    ?.copyWith(fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 2),
              Row(
                children: [
                  Flexible(
                    child: Text(
                      [
                        if (updateVersion != null && updateVersion!.isNotEmpty)
                          '${item.version} → $updateVersion'
                        else if (item.installedSize != null &&
                            item.installedSize!.isNotEmpty)
                          item.installedSize!
                        else if (item.version.isNotEmpty)
                          item.version
                        else
                          'latest',
                        if (item.repository != null &&
                            item.repository!.isNotEmpty)
                          item.repository!,
                      ].join(' · '),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.labelSmall?.copyWith(
                            color: updateVersion != null &&
                                    updateVersion!.isNotEmpty
                                ? scheme.primary
                                : scheme.onSurfaceVariant,
                            fontWeight: updateVersion != null &&
                                    updateVersion!.isNotEmpty
                                ? FontWeight.w600
                                : null,
                          ),
                    ),
                  ),
                  if (item.votes != null) ...[
                    const SizedBox(width: 6),
                    Icon(Icons.thumb_up_alt_outlined,
                        size: 11, color: scheme.onSurfaceVariant),
                    const SizedBox(width: 2),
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
              const Spacer(),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  if (item.isInstalled) ...[
                    if (onUpdate != null) ...[
                      AppButton(
                        label: 'Update',
                        icon: Icons.system_update_alt_rounded,
                        padding: const EdgeInsets.symmetric(
                            horizontal: 10, vertical: 7),
                        onPressed: isBusy ? null : onUpdate,
                      ),
                      const Spacer(),
                    ] else if (showInstalledBadge) ...[
                      Chip(
                        avatar: Icon(Icons.check_circle_rounded,
                            size: 14, color: scheme.primary),
                        label: const Text('Installed',
                            style: TextStyle(fontSize: 11.5)),
                        visualDensity: VisualDensity.compact,
                        materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        padding: const EdgeInsets.symmetric(horizontal: 2),
                        side: BorderSide.none,
                        backgroundColor:
                            scheme.primaryContainer.withValues(alpha: 0.45),
                      ),
                      const Spacer(),
                    ],
                    if (onRemove != null)
                      AppButton(
                        label: 'Remove',
                        icon: Icons.delete_outline_rounded,
                        variant: AppButtonVariant.outlined,
                        padding: const EdgeInsets.symmetric(
                            horizontal: 10, vertical: 7),
                        onPressed: isBusy ? null : onRemove,
                      ),
                  ] else if (onInstall != null) ...[
                    AppButton(
                      label: 'Install',
                      icon: Icons.download_rounded,
                      padding: const EdgeInsets.symmetric(
                          horizontal: 12, vertical: 8),
                      onPressed: isBusy ? null : onInstall,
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

  Widget _buildIcon(ColorScheme scheme, Color badgeColor, {double size = 40}) {
    final fallback = _fallbackIcon(badgeColor, size: size);
    return buildLocalIconWidget(
          item.iconPath,
          width: size,
          height: size,
          fit: BoxFit.contain,
          fallback: fallback,
        ) ??
        fallback;
  }

  Widget _fallbackIcon(Color badgeColor, {double size = 40}) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: badgeColor.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Icon(item.source.icon, color: badgeColor, size: size * 0.55),
    );
  }

  void _showDetailsDialog(BuildContext context) {
    showDialog<void>(
      context: context,
      builder: (ctx) {
        final scheme = Theme.of(ctx).colorScheme;
        final badgeColor = item.source.badgeColor(scheme);
        final isLocalExec = item.execPath != null &&
            item.execPath!.isNotEmpty &&
            !item.execPath!.startsWith('http://') &&
            !item.execPath!.startsWith('https://');

        return Dialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 520, maxHeight: 580),
            child: Padding(
              padding: const EdgeInsets.all(22),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    children: [
                      _buildIcon(scheme, badgeColor),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Flexible(
                                  child: Text(
                                    item.name,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: Theme.of(ctx)
                                        .textTheme
                                        .titleLarge
                                        ?.copyWith(fontWeight: FontWeight.w700),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                _SourceBadge(
                                  label: item.source.label,
                                  color: badgeColor,
                                ),
                              ],
                            ),
                            const SizedBox(height: 2),
                            Text(
                              [
                                if (item.version.isNotEmpty) item.version,
                                if (item.repository != null &&
                                    item.repository!.isNotEmpty)
                                  item.repository!,
                                if (item.installedSize != null &&
                                    item.installedSize!.isNotEmpty)
                                  item.installedSize!,
                              ].join(' · '),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: Theme.of(ctx)
                                  .textTheme
                                  .bodySmall
                                  ?.copyWith(color: scheme.onSurfaceVariant),
                            ),
                          ],
                        ),
                      ),
                      IconButton(
                        tooltip: 'Close',
                        onPressed: () => Navigator.of(ctx).pop(),
                        icon: const Icon(Icons.close_rounded),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  Flexible(
                    child: SingleChildScrollView(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            item.description.isNotEmpty
                                ? item.description
                                : 'No description available.',
                            style: Theme.of(ctx).textTheme.bodyMedium?.copyWith(
                                  color: scheme.onSurfaceVariant,
                                  height: 1.45,
                                ),
                          ),
                          const SizedBox(height: 16),
                          Container(
                            width: double.infinity,
                            padding: const EdgeInsets.all(14),
                            decoration: BoxDecoration(
                              color: scheme.surfaceContainerHigh,
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Column(
                              children: [
                                _detailRow(ctx, 'Package ID', item.id),
                                _detailRow(
                                  ctx,
                                  'Version',
                                  item.version.isNotEmpty
                                      ? item.version
                                      : 'latest',
                                ),
                                if (item.repository != null &&
                                    item.repository!.isNotEmpty)
                                  _detailRow(
                                      ctx, 'Repository', item.repository!),
                                if (item.maintainer != null &&
                                    item.maintainer!.isNotEmpty)
                                  _detailRow(
                                      ctx, 'Maintainer', item.maintainer!),
                                if (item.installedSize != null &&
                                    item.installedSize!.isNotEmpty)
                                  _detailRow(
                                      ctx, 'Size', item.installedSize!),
                                if (isLocalExec)
                                  _detailRow(
                                      ctx, 'Executable', item.execPath!),
                                if (item.desktopFilePath != null &&
                                    item.desktopFilePath!.isNotEmpty)
                                  _detailRow(ctx, 'Desktop Entry',
                                      item.desktopFilePath!),
                                if (item.githubRepo != null &&
                                    item.githubRepo!.isNotEmpty)
                                  _detailRow(
                                      ctx, 'GitHub Repo', item.githubRepo!),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  Row(
                    children: [
                      if (item.url != null && item.url!.isNotEmpty)
                        AppButton(
                          label: 'Website',
                          icon: Icons.open_in_new_rounded,
                          variant: AppButtonVariant.outlined,
                          isPill: true,
                          onPressed: () => launchUrl(Uri.parse(item.url!)),
                        ),
                      const Spacer(),
                      TextButton(
                        onPressed: () => Navigator.of(ctx).pop(),
                        child: const Text('Close'),
                      ),
                      if (item.isInstalled && onRemove != null) ...[
                        const SizedBox(width: 8),
                        AppButton(
                          label: 'Remove',
                          icon: Icons.delete_outline_rounded,
                          variant: AppButtonVariant.outlined,
                          isPill: true,
                          onPressed: isBusy
                              ? null
                              : () {
                                  Navigator.of(ctx).pop();
                                  onRemove?.call();
                                },
                        ),
                      ] else if (!item.isInstalled && onInstall != null) ...[
                        const SizedBox(width: 8),
                        AppButton(
                          label: 'Install',
                          icon: Icons.download_rounded,
                          isPill: true,
                          onPressed: isBusy
                              ? null
                              : () {
                                  Navigator.of(ctx).pop();
                                  onInstall?.call();
                                },
                        ),
                      ],
                    ],
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _detailRow(BuildContext context, String label, String value) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 112,
            child: Text(
              label,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                    fontWeight: FontWeight.w600,
                  ),
            ),
          ),
          Expanded(
            child: SelectableText(
              value,
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ),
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
