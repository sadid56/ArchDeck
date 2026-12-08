import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/services/shell_service.dart';

enum AdvisoryRisk { critical, high, medium, low }

class SecurityAdvisory {
  const SecurityAdvisory({
    required this.packageName,
    required this.issue,
    required this.cves,
    required this.risk,
    required this.riskLabel,
    required this.rawLine,
    this.isUpgradable = false,
  });

  final String packageName;
  final String issue;
  final List<String> cves;
  final AdvisoryRisk risk;
  final String riskLabel;
  final String rawLine;
  final bool isUpgradable;
}

class SecurityScanResult {
  const SecurityScanResult({
    required this.hasArchAudit,
    required this.advisories,
    required this.scannedAt,
  });

  final bool hasArchAudit;
  final List<SecurityAdvisory> advisories;
  final DateTime scannedAt;

  int get highOrCriticalCount => advisories
      .where((a) =>
          a.risk == AdvisoryRisk.critical || a.risk == AdvisoryRisk.high)
      .length;

  int get mediumCount =>
      advisories.where((a) => a.risk == AdvisoryRisk.medium).length;

  int get lowCount =>
      advisories.where((a) => a.risk == AdvisoryRisk.low).length;
}

class SecurityService {
  SecurityService(this._shell);

  final ShellService _shell;

  static final RegExp _advRegex = RegExp(
    r'^(\S+)\s+is affected by\s+(.+?)\.\s*\(([^)]+)\)\.\s*(.+?)!?$',
    caseSensitive: false,
  );

  Future<SecurityScanResult> scan() async {
    final hasAudit = await _shell.commandExists('arch-audit');
    if (!hasAudit) {
      return SecurityScanResult(
        hasArchAudit: false,
        advisories: const [],
        scannedAt: DateTime.now(),
      );
    }

    final results = await Future.wait([
      _shell.runCapture('arch-audit', ['-c']),
      _shell.runCapture('arch-audit', ['-u', '-q']),
    ]);

    final auditRes = results[0];
    final upgradableRes = results[1];
    final upgradablePkgs = upgradableRes.exitCode == 0
        ? (upgradableRes.stdout as String)
            .split('\n')
            .map((e) => e.trim())
            .where((e) => e.isNotEmpty)
            .toSet()
        : <String>{};

    final lines = (auditRes.stdout as String)
        .split('\n')
        .map((e) => e.trim())
        .where((e) => e.isNotEmpty);

    final advisories = lines
        .map((line) => _parseLine(line, upgradablePkgs))
        .toList()
      ..sort((a, b) => a.risk.index.compareTo(b.risk.index));

    return SecurityScanResult(
      hasArchAudit: true,
      advisories: advisories,
      scannedAt: DateTime.now(),
    );
  }

  Future<int> installArchAudit() {
    return _shell.runStreaming(
      'pacman',
      ['-S', '--noconfirm', 'arch-audit'],
      usePkexec: true,
      label: 'Installing arch-audit (Pacman)',
    );
  }

  Future<int> upgradeSystem() {
    return _shell.runStreaming(
      'pacman',
      ['-Syu', '--noconfirm'],
      usePkexec: true,
      label: 'Applying security updates (pacman -Syu)',
    );
  }

  SecurityAdvisory _parseLine(String line, Set<String> upgradablePkgs) {
    final m = _advRegex.firstMatch(line);
    if (m == null) {
      return SecurityAdvisory(
        packageName: line.split(' ').first,
        issue: line,
        cves: const [],
        risk: AdvisoryRisk.medium,
        riskLabel: 'Advisory',
        rawLine: line,
      );
    }

    final pkg = m.group(1)!;
    final issue = m.group(2)!;
    final cves = m
        .group(3)!
        .split(',')
        .map((e) => e.trim())
        .where((e) => e.isNotEmpty)
        .toList();
    final riskText = m.group(4)!.trim();
    final lower = riskText.toLowerCase();

    final risk = lower.contains('critical')
        ? AdvisoryRisk.critical
        : lower.contains('high')
            ? AdvisoryRisk.high
            : lower.contains('medium')
                ? AdvisoryRisk.medium
                : AdvisoryRisk.low;

    return SecurityAdvisory(
      packageName: pkg,
      issue: issue,
      cves: cves,
      risk: risk,
      riskLabel: riskText,
      rawLine: line,
      isUpgradable: upgradablePkgs.contains(pkg),
    );
  }
}

final securityServiceProvider = Provider<SecurityService>((ref) {
  return SecurityService(ref.watch(shellServiceProvider.notifier));
});
