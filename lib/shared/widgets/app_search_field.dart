import 'package:flutter/material.dart';

import 'app_button.dart';

/// Reusable Material 3 pill search field with optional clear & action button.
class AppSearchField extends StatelessWidget {
  const AppSearchField({
    super.key,
    required this.controller,
    required this.hintText,
    this.prefixIcon = Icons.search_rounded,
    this.height = 48,
    this.onChanged,
    this.onSubmitted,
    this.onClear,
    this.actionLabel,
    this.onActionPressed,
    this.isActionLoading = false,
  });

  final TextEditingController controller;
  final String hintText;
  final IconData prefixIcon;
  final double height;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onSubmitted;
  final VoidCallback? onClear;
  final String? actionLabel;
  final VoidCallback? onActionPressed;
  final bool isActionLoading;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final hasAction = actionLabel != null && onActionPressed != null;

    return Container(
      height: height,
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(24),
      ),
      padding: EdgeInsets.only(left: 16, right: hasAction ? 6 : 12),
      child: Row(
        children: [
          Icon(prefixIcon, size: 20, color: scheme.onSurfaceVariant),
          const SizedBox(width: 12),
          Expanded(
            child: TextField(
              controller: controller,
              onChanged: onChanged,
              onSubmitted: onSubmitted,
              decoration: InputDecoration(
                hintText: hintText,
                border: InputBorder.none,
                enabledBorder: InputBorder.none,
                focusedBorder: InputBorder.none,
                filled: false,
                contentPadding: EdgeInsets.zero,
              ),
            ),
          ),
          if (controller.text.isNotEmpty)
            IconButton(
              tooltip: 'Clear',
              icon: const Icon(Icons.close_rounded, size: 18),
              onPressed: () {
                controller.clear();
                onClear?.call();
              },
            ),
          if (hasAction)
            AppButton(
              label: actionLabel!,
              variant: AppButtonVariant.tonal,
              isPill: true,
              isLoading: isActionLoading,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              onPressed: onActionPressed,
            ),
        ],
      ),
    );
  }
}
