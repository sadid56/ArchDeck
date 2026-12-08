import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/services/shell_service.dart';

enum LogScope { system, kernel, warnings }

enum ErrorSeverity { important, review, ignorable }

class FailedServiceItem {
  const FailedServiceItem({
    required this.unit,
    required this.isUser,
    required this.description,
  });

  final String unit;
  final bool isUser;
  final String description;
}

class SystemLogEntry {
  const SystemLogEntry({
    required this.timestamp,
    required this.unit,
    required this.message,
    required this.priority,
    required this.severity,
  });

  final String timestamp;
  final String unit;
  final String message;
  final int priority;
  final ErrorSeverity severity;

  /// Classifies a journalctl entry as [ErrorSeverity.important],
  /// [ErrorSeverity.review], or [ErrorSeverity.ignorable] based on syslog
  /// priority and known Linux/Arch message patterns.
  static ErrorSeverity classifySeverity({
    required int priority,
    required String unit,
    required String message,
  }) {
    final lower = '${unit.toLowerCase()} ${message.toLowerCase()}';

    const importantPatterns = [
      'oom-kill',
      'out of memory',
      'i/o error',
      'ext4-fs error',
      'btrfs',
      'xfs',
      'hardware error',
      'machine check',
      'kernel panic',
      'segfault',
      'failed to start',
      'read-only file system',
      'watchdog',
      'critical',
    ];
    if (priority <= 2 || importantPatterns.any(lower.contains)) {
      return ErrorSeverity.important;
    }

    const ignorablePatterns = [
      'acpi bios error',
      'acpi error',
      'gkr-pam: unable to locate daemon control file',
      'ucsi_acpi',
      'device descriptor read',
      'unable to enumerate usb',
      'avrcp',
      'btusb',
    ];
    if (ignorablePatterns.any(lower.contains) || priority >= 4) {
      return ErrorSeverity.ignorable;
    }

    return ErrorSeverity.review;
  }
}

class ErrorLogsService {
  ErrorLogsService(this._shell);

  final ShellService _shell;

  /// Lists failed systemd services (`systemctl --failed` and `--user --failed`).
  Future<List<FailedServiceItem>> listFailedServices() async {
    final items = <FailedServiceItem>[];

    for (final isUser in [false, true]) {
      final args = [
        if (isUser) '--user',
        '--failed',
        '--no-legend',
        '--plain',
        '--no-pager',
      ];
      final res = await _shell.runCapture('systemctl', args);
      if (res.exitCode != 0) continue;

      for (final raw in (res.stdout as String).split('\n')) {
        final line = raw.trim();
        if (line.isEmpty) continue;
        // Format: "unit.service loaded failed failed Description text"
        final parts = line.split(RegExp(r'\s+'));
        if (parts.isEmpty) continue;
        final unit = parts[0];
        final desc = parts.length > 4 ? parts.sublist(4).join(' ') : '';
        items.add(
          FailedServiceItem(unit: unit, isUser: isUser, description: desc),
        );
      }
    }

    return items;
  }

  /// Fetches current-boot journal entries for [scope].
  Future<List<SystemLogEntry>> fetchJournalLogs(
    LogScope scope, {
    int limit = 100,
  }) async {
    final args = <String>[
      '-b',
      '--no-pager',
      '-n',
      '$limit',
      '-o',
      'json',
      if (scope == LogScope.kernel) '-k',
      '-p',
      scope == LogScope.warnings ? 'warning' : 'err',
    ];

    final res = await _shell.runCapture('journalctl', args);
    final stdout = (res.stdout as String).trim();
    if (res.exitCode != 0 || stdout.isEmpty) return [];

    final entries = <SystemLogEntry>[];
    for (final line in stdout.split('\n')) {
      if (line.trim().isEmpty) continue;
      try {
        final json = jsonDecode(line) as Map<String, dynamic>;
        final msg = (json['MESSAGE'] ?? '').toString().trim();
        if (msg.isEmpty) continue;

        final unit = (json['_SYSTEMD_UNIT'] ??
                json['SYSLOG_IDENTIFIER'] ??
                (scope == LogScope.kernel ? 'kernel' : 'system'))
            .toString();

        final prio =
            int.tryParse((json['PRIORITY'] ?? '3').toString()) ?? 3;

        String ts = '';
        final usecStr = json['__REALTIME_TIMESTAMP']?.toString();
        final usec = usecStr != null ? int.tryParse(usecStr) : null;
        if (usec != null) {
          final dt =
              DateTime.fromMicrosecondsSinceEpoch(usec, isUtc: false);
          final h = dt.hour.toString().padLeft(2, '0');
          final m = dt.minute.toString().padLeft(2, '0');
          final s = dt.second.toString().padLeft(2, '0');
          ts = '$h:$m:$s';
        }

        entries.add(
          SystemLogEntry(
            timestamp: ts,
            unit: unit,
            message: msg,
            priority: prio,
            severity: SystemLogEntry.classifySeverity(
              priority: prio,
              unit: unit,
              message: msg,
            ),
          ),
        );
      } catch (_) {}
    }

    return entries.reversed.toList();
  }

  /// Fetches the last 50 log lines for a specific systemd unit.
  Future<String> getUnitLogs(String unit, {bool isUser = false}) async {
    final res = await _shell.runCapture('journalctl', [
      if (isUser) '--user',
      '-u',
      unit,
      '-n',
      '50',
      '--no-pager',
    ]);
    final out = (res.stdout as String).trim();
    if (out.isNotEmpty) return out;
    final err = (res.stderr as String).trim();
    return err.isNotEmpty ? err : 'No logs found for $unit.';
  }

  /// Restarts a failed systemd service (`pkexec` for system units, unprivileged for `--user`).
  Future<int> restartUnit(String unit, {bool isUser = false}) {
    return _shell.runStreaming(
      'systemctl',
      [if (isUser) '--user', 'restart', unit],
      usePkexec: !isUser,
      label: 'Restarting $unit',
    );
  }

  /// Clears a failed/stale systemd unit state (`systemctl reset-failed`).
  Future<int> resetFailedUnit(String unit, {bool isUser = false}) async {
    final res = await _shell.runCapture(
      'systemctl',
      [if (isUser) '--user', 'reset-failed', unit],
      usePkexec: !isUser,
    );
    return res.exitCode;
  }
}

final errorLogsServiceProvider = Provider<ErrorLogsService>((ref) {
  return ErrorLogsService(ref.watch(shellServiceProvider.notifier));
});
