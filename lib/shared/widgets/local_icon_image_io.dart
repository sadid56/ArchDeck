import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:flutter_svg/flutter_svg.dart';

Widget? buildLocalIconWidget(
  String? path, {
  required double width,
  required double height,
  BoxFit fit = BoxFit.cover,
  Widget? fallback,
}) {
  if (path == null || path.isEmpty) return fallback;

  if (path.startsWith('http://') || path.startsWith('https://')) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(10),
      child: Image.network(
        path,
        width: width,
        height: height,
        fit: fit,
        errorBuilder: (_, __, ___) => fallback ?? const SizedBox.shrink(),
      ),
    );
  }

  final file = File(path);
  if (!file.existsSync()) return fallback;

  if (path.toLowerCase().endsWith('.svg')) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(10),
      child: SvgPicture.file(
        file,
        width: width,
        height: height,
        fit: BoxFit.contain,
        placeholderBuilder: (_) => fallback ?? const SizedBox.shrink(),
      ),
    );
  }

  return ClipRRect(
    borderRadius: BorderRadius.circular(10),
    child: Image.file(
      file,
      width: width,
      height: height,
      fit: fit,
      errorBuilder: (_, __, ___) => fallback ?? const SizedBox.shrink(),
    ),
  );
}
