import 'package:flutter/material.dart';

class SourceFilterOption<T> {
  const SourceFilterOption({
    required this.value,
    required this.label,
    this.icon,
  });

  final T value;
  final String label;
  final IconData? icon;
}

/// Reusable Material 3 dropdown filter pill built with [MenuAnchor] so it
/// opens cleanly below the trigger in both Explore and Installed screens.
class SourceFilterDropdown<T> extends StatelessWidget {
  const SourceFilterDropdown({
    super.key,
    required this.value,
    required this.options,
    required this.onChanged,
    this.height = 46,
    this.expanded = false,
    this.borderRadius = 24,
  });

  final T value;
  final List<SourceFilterOption<T>> options;
  final ValueChanged<T> onChanged;
  final double height;
  final bool expanded;
  final double borderRadius;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final selected = options.firstWhere(
      (o) => o.value == value,
      orElse: () => options.first,
    );

    return MenuAnchor(
      alignmentOffset: const Offset(0, 6),
      style: MenuStyle(
        backgroundColor: WidgetStatePropertyAll(scheme.surfaceContainerHigh),
        surfaceTintColor: const WidgetStatePropertyAll(Colors.transparent),
        shape: WidgetStatePropertyAll(
          RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        ),
        padding: const WidgetStatePropertyAll(EdgeInsets.symmetric(vertical: 6)),
      ),
      menuChildren: options.map((opt) {
        final isSelected = opt.value == value;
        return MenuItemButton(
          onPressed: () => onChanged(opt.value),
          leadingIcon: opt.icon != null
              ? Icon(
                  opt.icon,
                  size: 18,
                  color: isSelected ? scheme.primary : scheme.onSurfaceVariant,
                )
              : null,
          trailingIcon: isSelected
              ? Icon(Icons.check_rounded, size: 18, color: scheme.primary)
              : const SizedBox(width: 18),
          style: MenuItemButton.styleFrom(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            backgroundColor: isSelected
                ? scheme.secondaryContainer.withValues(alpha: 0.55)
                : Colors.transparent,
          ),
          child: Text(
            opt.label,
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  fontWeight: isSelected ? FontWeight.w600 : FontWeight.w400,
                ),
          ),
        );
      }).toList(),
      builder: (context, controller, child) {
        return Material(
          color: scheme.surfaceContainerHigh,
          borderRadius: BorderRadius.circular(borderRadius),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: () {
              if (controller.isOpen) {
                controller.close();
              } else {
                controller.open();
              }
            },
            borderRadius: BorderRadius.circular(borderRadius),
            child: SizedBox(
              height: height,
              width: expanded ? double.infinity : null,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Row(
                  mainAxisSize: expanded ? MainAxisSize.max : MainAxisSize.min,
                  children: [
                    if (selected.icon != null) ...[
                      Icon(
                        selected.icon,
                        size: 18,
                        color: scheme.onSurfaceVariant,
                      ),
                      const SizedBox(width: 8),
                    ],
                    if (expanded)
                      Expanded(
                        child: Text(
                          selected.label,
                          style:
                              Theme.of(context).textTheme.bodyMedium?.copyWith(
                                    fontWeight: FontWeight.w500,
                                  ),
                        ),
                      )
                    else
                      Text(
                        selected.label,
                        style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                              fontWeight: FontWeight.w500,
                            ),
                      ),
                    const SizedBox(width: 6),
                    Icon(
                      controller.isOpen
                          ? Icons.expand_less_rounded
                          : Icons.expand_more_rounded,
                      size: 20,
                      color: scheme.onSurfaceVariant,
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}
