import 'package:flutter/material.dart';

/// Supported software distribution formats in ArchDeck.
enum PackageSource {
  pacman,
  aur,
  chaoticAur,
  flatpak,
  snap,
  kdeWidget,
  firmware,
  appImage,
  tarball;

  String get label {
    switch (this) {
      case PackageSource.pacman:
        return 'Pacman';
      case PackageSource.aur:
        return 'AUR';
      case PackageSource.chaoticAur:
        return 'Chaotic-AUR';
      case PackageSource.flatpak:
        return 'Flatpak';
      case PackageSource.snap:
        return 'Snap';
      case PackageSource.kdeWidget:
        return 'KDE Widget';
      case PackageSource.firmware:
        return 'Firmware';
      case PackageSource.appImage:
        return 'AppImage';
      case PackageSource.tarball:
        return 'Tarball';
    }
  }

  Color badgeColor(ColorScheme scheme) {
    switch (this) {
      case PackageSource.pacman:
        return const Color(0xFF1793D1);
      case PackageSource.aur:
        return const Color(0xFFF59E0B);
      case PackageSource.chaoticAur:
        return const Color(0xFFEC4899);
      case PackageSource.flatpak:
        return const Color(0xFF4A86CF);
      case PackageSource.snap:
        return const Color(0xFF22C55E);
      case PackageSource.kdeWidget:
        return const Color(0xFF3DAEE9);
      case PackageSource.firmware:
        return const Color(0xFF6366F1);
      case PackageSource.appImage:
        return const Color(0xFF10B981);
      case PackageSource.tarball:
        return const Color(0xFF8B5CF6);
    }
  }

  IconData get icon {
    switch (this) {
      case PackageSource.pacman:
        return Icons.inventory_2_outlined;
      case PackageSource.aur:
        return Icons.build_circle_outlined;
      case PackageSource.chaoticAur:
        return Icons.bolt_rounded;
      case PackageSource.flatpak:
        return Icons.layers_outlined;
      case PackageSource.snap:
        return Icons.widgets_outlined;
      case PackageSource.kdeWidget:
        return Icons.extension_outlined;
      case PackageSource.firmware:
        return Icons.memory_rounded;
      case PackageSource.appImage:
        return Icons.apps_rounded;
      case PackageSource.tarball:
        return Icons.archive_outlined;
    }
  }
}

/// Unified representation of a package or application across all 5 sources.
class PackageItem {
  const PackageItem({
    required this.id,
    required this.name,
    required this.version,
    required this.description,
    required this.source,
    this.isInstalled = false,
    this.repository,
    this.maintainer,
    this.url,
    this.votes,
    this.iconPath,
    this.execPath,
    this.desktopFilePath,
    this.symlinkPath,
    this.githubRepo,
    this.installedSize,
    this.isClassic = false,
  });

  final String id;
  final String name;
  final String version;
  final String description;
  final PackageSource source;
  final bool isInstalled;
  final String? repository;
  final String? maintainer;
  final String? url;
  final int? votes;
  final String? iconPath;
  final String? execPath;
  final String? desktopFilePath;
  final String? symlinkPath;
  final String? githubRepo;
  final String? installedSize;
  final bool isClassic;

  PackageItem copyWith({
    String? id,
    String? name,
    String? version,
    String? description,
    PackageSource? source,
    bool? isInstalled,
    String? repository,
    String? maintainer,
    String? url,
    int? votes,
    String? iconPath,
    String? execPath,
    String? desktopFilePath,
    String? symlinkPath,
    String? githubRepo,
    String? installedSize,
    bool? isClassic,
  }) {
    return PackageItem(
      id: id ?? this.id,
      name: name ?? this.name,
      version: version ?? this.version,
      description: description ?? this.description,
      source: source ?? this.source,
      isInstalled: isInstalled ?? this.isInstalled,
      repository: repository ?? this.repository,
      maintainer: maintainer ?? this.maintainer,
      url: url ?? this.url,
      votes: votes ?? this.votes,
      iconPath: iconPath ?? this.iconPath,
      execPath: execPath ?? this.execPath,
      desktopFilePath: desktopFilePath ?? this.desktopFilePath,
      symlinkPath: symlinkPath ?? this.symlinkPath,
      githubRepo: githubRepo ?? this.githubRepo,
      installedSize: installedSize ?? this.installedSize,
      isClassic: isClassic ?? this.isClassic,
    );
  }
}

/// Available update entry aggregated from any supported source.
class UpdateItem {
  const UpdateItem({
    required this.id,
    required this.name,
    required this.currentVersion,
    required this.newVersion,
    required this.source,
    this.repository,
    this.downloadUrl,
  });

  final String id;
  final String name;
  final String currentVersion;
  final String newVersion;
  final PackageSource source;
  final String? repository;
  final String? downloadUrl;
}

/// Persisted metadata for locally integrated AppImages and Tarballs.
class LocalAppRecord {
  const LocalAppRecord({
    required this.id,
    required this.name,
    required this.source,
    required this.version,
    required this.installPath,
    required this.execPath,
    required this.installedAt,
    this.description = '',
    this.iconPath,
    this.desktopFilePath,
    this.symlinkPath,
    this.githubRepo,
  });

  final String id;
  final String name;
  final PackageSource source;
  final String version;
  final String installPath;
  final String execPath;
  final DateTime installedAt;
  final String description;
  final String? iconPath;
  final String? desktopFilePath;
  final String? symlinkPath;
  final String? githubRepo;

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'source': source.name,
        'version': version,
        'installPath': installPath,
        'execPath': execPath,
        'installedAt': installedAt.toIso8601String(),
        'description': description,
        'iconPath': iconPath,
        'desktopFilePath': desktopFilePath,
        'symlinkPath': symlinkPath,
        'githubRepo': githubRepo,
      };

  factory LocalAppRecord.fromJson(Map<String, dynamic> json) {
    final sourceStr = json['source'] as String? ?? 'appImage';
    final parsedSource = PackageSource.values.firstWhere(
      (e) => e.name == sourceStr,
      orElse: () => PackageSource.appImage,
    );
    return LocalAppRecord(
      id: json['id'] as String,
      name: json['name'] as String,
      source: parsedSource,
      version: json['version'] as String? ?? 'local',
      installPath: json['installPath'] as String,
      execPath: json['execPath'] as String,
      installedAt: DateTime.tryParse(json['installedAt'] as String? ?? '') ??
          DateTime.now(),
      description: json['description'] as String? ?? '',
      iconPath: json['iconPath'] as String?,
      desktopFilePath: json['desktopFilePath'] as String?,
      symlinkPath: json['symlinkPath'] as String?,
      githubRepo: json['githubRepo'] as String?,
    );
  }

  PackageItem toPackageItem() => PackageItem(
        id: id,
        name: name,
        version: version,
        description: description.isNotEmpty
            ? description
            : 'Locally integrated ${source.label} application',
        source: source,
        isInstalled: true,
        repository: 'local',
        iconPath: iconPath,
        execPath: execPath,
        desktopFilePath: desktopFilePath,
        symlinkPath: symlinkPath,
        githubRepo: githubRepo,
      );
}

enum RemovalRiskLevel { low, medium, high }

/// Pre-uninstall dependency & conflict risk analysis for a package.
class RemovalRiskReport {
  const RemovalRiskReport({
    required this.level,
    this.requiredBy = const [],
    this.optionalFor = const [],
    this.isCoreSystem = false,
  });

  final RemovalRiskLevel level;
  final List<String> requiredBy;
  final List<String> optionalFor;
  final bool isCoreSystem;
}
