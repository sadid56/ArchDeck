import 'package:flutter/material.dart';

enum AppButtonVariant { filled, tonal, outlined, destructive }

/// Reusable Material 3 button with built-in loading state and icon support.
class AppButton extends StatelessWidget {
  const AppButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
    this.variant = AppButtonVariant.filled,
    this.isLoading = false,
    this.isPill = false,
    this.expanded = false,
    this.padding,
  });

  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;
  final AppButtonVariant variant;
  final bool isLoading;
  final bool isPill;
  final bool expanded;
  final EdgeInsetsGeometry? padding;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final effectiveOnPressed = isLoading ? null : onPressed;
    final shape = isPill
        ? const StadiumBorder()
        : RoundedRectangleBorder(borderRadius: BorderRadius.circular(12));

    final Widget? leading = isLoading
        ? const SizedBox(
            width: 16,
            height: 16,
            child: CircularProgressIndicator(strokeWidth: 2),
          )
        : (icon != null ? Icon(icon, size: 18) : null);

    Widget button;
    switch (variant) {
      case AppButtonVariant.filled:
        final style = FilledButton.styleFrom(shape: shape, padding: padding);
        button = leading != null
            ? FilledButton.icon(
                onPressed: effectiveOnPressed,
                style: style,
                icon: leading,
                label: Text(label, maxLines: 1, softWrap: false, overflow: TextOverflow.ellipsis),
              )
            : FilledButton(
                onPressed: effectiveOnPressed,
                style: style,
                child: Text(label, maxLines: 1, softWrap: false, overflow: TextOverflow.ellipsis),
              );
        break;
      case AppButtonVariant.tonal:
        final style = FilledButton.styleFrom(shape: shape, padding: padding);
        button = leading != null
            ? FilledButton.tonalIcon(
                onPressed: effectiveOnPressed,
                style: style,
                icon: leading,
                label: Text(label, maxLines: 1, softWrap: false, overflow: TextOverflow.ellipsis),
              )
            : FilledButton.tonal(
                onPressed: effectiveOnPressed,
                style: style,
                child: Text(label, maxLines: 1, softWrap: false, overflow: TextOverflow.ellipsis),
              );
        break;
      case AppButtonVariant.outlined:
        final style = OutlinedButton.styleFrom(shape: shape, padding: padding);
        button = leading != null
            ? OutlinedButton.icon(
                onPressed: effectiveOnPressed,
                style: style,
                icon: leading,
                label: Text(label, maxLines: 1, softWrap: false, overflow: TextOverflow.ellipsis),
              )
            : OutlinedButton(
                onPressed: effectiveOnPressed,
                style: style,
                child: Text(label, maxLines: 1, softWrap: false, overflow: TextOverflow.ellipsis),
              );
        break;
      case AppButtonVariant.destructive:
        final style = FilledButton.styleFrom(
          shape: shape,
          padding: padding,
          backgroundColor: scheme.error,
          foregroundColor: scheme.onError,
        );
        button = leading != null
            ? FilledButton.icon(
                onPressed: effectiveOnPressed,
                style: style,
                icon: leading,
                label: Text(label, maxLines: 1, softWrap: false, overflow: TextOverflow.ellipsis),
              )
            : FilledButton(
                onPressed: effectiveOnPressed,
                style: style,
                child: Text(label, maxLines: 1, softWrap: false, overflow: TextOverflow.ellipsis),
              );
        break;
    }

    if (expanded) {
      return SizedBox(width: double.infinity, child: button);
    }
    return button;
  }
}
