import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:flutter_svg/flutter_svg.dart';

Widget? buildLocalIconWidget(
  String? path, {
  required double width,
  required double height,
  BoxFit fit = BoxFit.cover,
}) {
  if (path == null || path.isEmpty) return null;
  final file = File(path);
  if (!file.existsSync()) return null;

  if (path.toLowerCase().endsWith('.svg')) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(10),
      child: SvgPicture.file(
        file,
        width: width,
        height: height,
        fit: BoxFit.contain,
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
    ),
  );
}
