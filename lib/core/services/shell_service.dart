import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Single log line emitted by [ShellService] for the live console drawer.
class ShellLogEntry {
  ShellLogEntry({
    required this.timestamp,
    required this.message,
    this.isError = false,
    this.isCommand = false,
  });

  final DateTime timestamp;
  final String message;
  final bool isError;
  final bool isCommand;
}

/// Immutable state for the active command runner & task progress modal.
class ConsoleState {
  const ConsoleState({
    this.logs = const [],
    this.taskLogs = const [],
    this.isRunning = false,
    this.activeLabel,
    this.isExpanded = false,
    this.lastExitCode,
    this.progress,
    this.progressLabel,
  });

  final List<ShellLogEntry> logs;
  final List<ShellLogEntry> taskLogs;
  final bool isRunning;
  final String? activeLabel;
  final bool isExpanded;
  final int? lastExitCode;
  final double? progress;
  final String? progressLabel;

  ConsoleState copyWith({
    List<ShellLogEntry>? logs,
    List<ShellLogEntry>? taskLogs,
    bool? isRunning,
    String? activeLabel,
    bool? isExpanded,
    int? lastExitCode,
    double? progress,
    String? progressLabel,
    bool clearProgress = false,
    bool clearActiveLabel = false,
    bool clearExitCode = false,
  }) {
    return ConsoleState(
      logs: logs ?? this.logs,
      taskLogs: taskLogs ?? this.taskLogs,
      isRunning: isRunning ?? this.isRunning,
      activeLabel: clearActiveLabel ? null : (activeLabel ?? this.activeLabel),
      isExpanded: isExpanded ?? this.isExpanded,
      lastExitCode: clearExitCode ? null : (lastExitCode ?? this.lastExitCode),
      progress: clearProgress ? null : (progress ?? this.progress),
      progressLabel:
          clearProgress ? null : (progressLabel ?? this.progressLabel),
    );
  }
}

/// Manages real-time process execution, pkexec privilege escalation,
/// ANSI color stripping, and live log streaming.
class ShellService extends StateNotifier<ConsoleState> {
  ShellService() : super(const ConsoleState());

  static final RegExp _ansiRegex = RegExp(
    r'\x1B(?:\[[0-9;?]*[ -/]*[@-~]|\][^\x07\x1B]*(?:\x07|\x1B\\)|[@-Z\\-_])',
  );

  static String stripAnsi(String input) => input.replaceAll(_ansiRegex, '');

  void setExpanded(bool expanded) {
    state = state.copyWith(isExpanded: expanded);
  }

  void toggleExpanded() {
    state = state.copyWith(isExpanded: !state.isExpanded);
  }

  void clearLogs() {
    state = state.copyWith(logs: []);
  }

  /// Starts a tracked non-process task (e.g. local AppImage / archive install)
  /// so the progress modal opens and streams logs.
  void startTask(String label) {
    _knownTotalSize = null;
    _cancelRequested = false;
    state = state.copyWith(
      taskLogs: const [],
      isRunning: true,
      activeLabel: label,
      clearExitCode: true,
      clearProgress: true,
    );
    appendLog('\$ $label', isCommand: true);
  }

  void updateTaskProgress(double? progress, {String? progressLabel}) {
    state = state.copyWith(
      progress: progress,
      progressLabel: progressLabel,
    );
  }

  void finishTask({required bool success}) {
    appendLog(
      success
          ? '✓ Completed with exit code 0'
          : '✗ Failed with exit code 1',
      isError: !success,
      isCommand: true,
    );
    state = state.copyWith(
      isRunning: false,
      progress: success ? 1.0 : state.progress,
      lastExitCode: success ? 0 : 1,
    );
  }

  void appendLog(String message, {bool isError = false, bool isCommand = false}) {
    final cleaned = stripAnsi(message).trimRight();
    if (cleaned.isEmpty) return;
    final entry = ShellLogEntry(
      timestamp: DateTime.now(),
      message: cleaned,
      isError: isError,
      isCommand: isCommand,
    );
    final updated = [...state.logs, entry];
    // Keep up to 2000 lines in memory so long builds stay snappy.
    final trimmed =
        updated.length > 2000 ? updated.sublist(updated.length - 2000) : updated;

    final updatedTask = [...state.taskLogs, entry];
    final trimmedTask = updatedTask.length > 800
        ? updatedTask.sublist(updatedTask.length - 800)
        : updatedTask;

    state = state.copyWith(logs: trimmed, taskLogs: trimmedTask);
  }

  static final RegExp _totalDownloadRegex = RegExp(
    r'Total Download Size:\s*([\d.]+\s*[KMGTP]?i?B)',
    caseSensitive: false,
  );
  static final RegExp _fractionSizeRegex = RegExp(
    r'([\d.]+\s*[KMGTP]?i?B)\s*/\s*([\d.]+\s*[KMGTP]?i?B)',
    caseSensitive: false,
  );
  static final RegExp _singleSizeRegex = RegExp(
    r'([\d.]+\s*[KMGTP]?i?B)(?:/s)?',
    caseSensitive: false,
  );
  static final RegExp _percentRegex = RegExp(r'(\d{1,3})%');
  static final RegExp _stepCountRegex = RegExp(r'\(\s*(\d+)\s*/\s*(\d+)\s*\)');

  String? _knownTotalSize;
  Process? _activeProcess;
  bool _cancelRequested = false;

  /// Cancels the currently running streaming process (if any).
  Future<void> cancelActiveTask() async {
    final proc = _activeProcess;
    if (proc == null || !state.isRunning) return;
    _cancelRequested = true;
    appendLog('⚠ Cancelling task...', isError: true, isCommand: true);
    try {
      proc.kill(ProcessSignal.sigterm);
      await Future<void>.delayed(const Duration(milliseconds: 800));
      if (_activeProcess == proc && state.isRunning) {
        proc.kill(ProcessSignal.sigkill);
      }
    } catch (_) {}
  }

  void _parseProgressFromLine(String rawLine) {
    final line = stripAnsi(rawLine).trim();
    if (line.isEmpty) return;

    final totalMatch = _totalDownloadRegex.firstMatch(line);
    if (totalMatch != null) {
      _knownTotalSize = totalMatch.group(1)!.trim();
    }

    double? nextProgress = state.progress;
    String? nextLabel = state.progressLabel;

    final pctMatch = _percentRegex.firstMatch(line);
    if (pctMatch != null) {
      final pct = int.tryParse(pctMatch.group(1)!);
      if (pct != null && pct >= 0 && pct <= 100) {
        nextProgress = pct / 100.0;
      }
    } else {
      final stepMatch = _stepCountRegex.firstMatch(line);
      if (stepMatch != null) {
        final cur = int.tryParse(stepMatch.group(1)!);
        final tot = int.tryParse(stepMatch.group(2)!);
        if (cur != null && tot != null && tot > 0 && cur <= tot) {
          nextProgress = cur / tot;
          nextLabel = '$cur / $tot';
        }
      }
    }

    final fracMatch = _fractionSizeRegex.firstMatch(line);
    if (fracMatch != null) {
      nextLabel = '${fracMatch.group(1)!.trim()} / ${fracMatch.group(2)!.trim()}';
    } else if (_knownTotalSize != null && nextProgress != null) {
      final totalMb = _parseSizeToMb(_knownTotalSize!);
      if (totalMb != null) {
        final doneMb = (totalMb * nextProgress).toStringAsFixed(1);
        nextLabel = '$doneMb MiB / $_knownTotalSize';
      } else {
        nextLabel = 'Total: $_knownTotalSize';
      }
    } else if (pctMatch != null) {
      final sizeMatch = _singleSizeRegex.firstMatch(line);
      if (sizeMatch != null && !line.contains('/s')) {
        nextLabel = sizeMatch.group(1)!.trim();
      }
    }

    if (nextProgress != state.progress || nextLabel != state.progressLabel) {
      state = state.copyWith(
        progress: nextProgress,
        progressLabel: nextLabel,
      );
    }
  }

  static double? _parseSizeToMb(String raw) {
    final m = RegExp(r'([\d.]+)\s*([KMGTP]?i?B)', caseSensitive: false)
        .firstMatch(raw);
    if (m == null) return null;
    final val = double.tryParse(m.group(1)!);
    if (val == null) return null;
    final unit = m.group(2)!.toUpperCase();
    if (unit.startsWith('G')) return val * 1024;
    if (unit.startsWith('M')) return val;
    if (unit.startsWith('K')) return val / 1024;
    return val / (1024 * 1024);
  }

  /// Checks if a binary exists in PATH.
  Future<bool> commandExists(String binary) async {
    if (kIsWeb) return false;
    try {
      final result = await Process.run('which', [binary]);
      return result.exitCode == 0;
    } catch (_) {
      return false;
    }
  }

  /// Runs a short-lived non-interactive command and captures stdout/stderr.
  /// Never use [usePkexec] for AUR helpers, Flatpak (--user), or AppImages.
  Future<ProcessResult> runCapture(
    String executable,
    List<String> arguments, {
    bool usePkexec = false,
    String? workingDirectory,
    Map<String, String>? environment,
  }) async {
    if (kIsWeb) {
      return ProcessResult(0, 127, '', 'Web preview mode');
    }
    final cmd = usePkexec ? 'pkexec' : executable;
    final args = usePkexec ? [executable, ...arguments] : arguments;
    try {
      return await Process.run(
        cmd,
        args,
        workingDirectory: workingDirectory,
        environment: environment,
      );
    } catch (e) {
      return ProcessResult(0, 127, '', e.toString());
    }
  }

  /// Streams a command in real time and updates task progress/logs.
  Future<int> runStreaming(
    String executable,
    List<String> arguments, {
    bool usePkexec = false,
    String? workingDirectory,
    Map<String, String>? environment,
    String? label,
  }) async {
    final cmd = usePkexec ? 'pkexec' : executable;
    final args = usePkexec ? [executable, ...arguments] : arguments;
    final displayCmd = '$cmd ${args.join(' ')}';

    final alreadyRunning = state.isRunning;
    if (!alreadyRunning) {
      _knownTotalSize = null;
      _cancelRequested = false;
      state = state.copyWith(
        taskLogs: const [],
        isRunning: true,
        activeLabel: label ?? displayCmd,
        clearExitCode: true,
        clearProgress: true,
      );
    } else if (label != null) {
      state = state.copyWith(activeLabel: label);
    }

    appendLog('\$ $displayCmd', isCommand: true);

    if (kIsWeb) {
      appendLog(
        'Web preview mode: shell execution requires Arch Linux desktop.',
        isError: true,
      );
      state = state.copyWith(
        isRunning: false,
        lastExitCode: 1,
      );
      return 1;
    }

    try {
      final process = await Process.start(
        cmd,
        args,
        workingDirectory: workingDirectory,
        environment: environment,
      );
      _activeProcess = process;

      final splitter = RegExp(r'\r\n|\n|\r');
      void handleChunk(String chunk, {required bool isError}) {
        for (final line in chunk.split(splitter)) {
          final cleaned = stripAnsi(line).trimRight();
          if (cleaned.isEmpty) continue;
          _parseProgressFromLine(cleaned);
          appendLog(cleaned, isError: isError);
        }
      }

      final stdoutSub = process.stdout
          .transform(utf8.decoder)
          .listen((chunk) => handleChunk(chunk, isError: false));

      final stderrSub = process.stderr
          .transform(utf8.decoder)
          .listen((chunk) => handleChunk(chunk, isError: true));

      final exitCode = await process.exitCode;
      _activeProcess = null;
      await Future.wait([stdoutSub.cancel(), stderrSub.cancel()]);

      final effectiveCode = _cancelRequested ? -1 : exitCode;
      appendLog(
        _cancelRequested
            ? '✗ Cancelled by user'
            : exitCode == 0
                ? '✓ Completed with exit code 0'
                : '✗ Failed with exit code $exitCode',
        isError: effectiveCode != 0,
        isCommand: true,
      );

      state = state.copyWith(
        isRunning: false,
        progress: effectiveCode == 0 ? 1.0 : state.progress,
        lastExitCode: effectiveCode,
      );
      return effectiveCode;
    } catch (e) {
      _activeProcess = null;
      appendLog('Error starting process: $e', isError: true);
      state = state.copyWith(
        isRunning: false,
        lastExitCode: -1,
      );
      return -1;
    }
  }
}

final shellServiceProvider =
    StateNotifierProvider<ShellService, ConsoleState>((ref) {
  return ShellService();
});
