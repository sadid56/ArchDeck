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

/// Immutable state for the live console drawer and active command runner.
class ConsoleState {
  const ConsoleState({
    this.logs = const [],
    this.isRunning = false,
    this.activeLabel,
    this.isExpanded = false,
    this.lastExitCode,
  });

  final List<ShellLogEntry> logs;
  final bool isRunning;
  final String? activeLabel;
  final bool isExpanded;
  final int? lastExitCode;

  ConsoleState copyWith({
    List<ShellLogEntry>? logs,
    bool? isRunning,
    String? activeLabel,
    bool? isExpanded,
    int? lastExitCode,
  }) {
    return ConsoleState(
      logs: logs ?? this.logs,
      isRunning: isRunning ?? this.isRunning,
      activeLabel: activeLabel ?? this.activeLabel,
      isExpanded: isExpanded ?? this.isExpanded,
      lastExitCode: lastExitCode ?? this.lastExitCode,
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
    state = state.copyWith(logs: trimmed);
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

  /// Streams a command in real time to the Live Console Output Drawer.
  /// Automatically opens the drawer when a task starts.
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

    state = state.copyWith(
      isRunning: true,
      activeLabel: label ?? displayCmd,
      isExpanded: true,
      lastExitCode: null,
    );

    appendLog('\$ $displayCmd', isCommand: true);

    if (kIsWeb) {
      appendLog(
        'Web preview mode: shell execution requires Arch Linux desktop.',
        isError: true,
      );
      state = state.copyWith(
        isRunning: false,
        activeLabel: null,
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

      final stdoutSub = process.stdout
          .transform(utf8.decoder)
          .transform(const LineSplitter())
          .listen((line) => appendLog(line));

      final stderrSub = process.stderr
          .transform(utf8.decoder)
          .transform(const LineSplitter())
          .listen((line) => appendLog(line, isError: true));

      final exitCode = await process.exitCode;
      await Future.wait([stdoutSub.cancel(), stderrSub.cancel()]);

      appendLog(
        exitCode == 0
            ? '✓ Completed with exit code 0'
            : '✗ Failed with exit code $exitCode',
        isError: exitCode != 0,
        isCommand: true,
      );

      state = state.copyWith(
        isRunning: false,
        activeLabel: null,
        lastExitCode: exitCode,
      );
      return exitCode;
    } catch (e) {
      appendLog('Error starting process: $e', isError: true);
      state = state.copyWith(
        isRunning: false,
        activeLabel: null,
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
