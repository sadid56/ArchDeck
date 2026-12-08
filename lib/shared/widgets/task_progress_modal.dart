import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../core/services/shell_service.dart';
import '../../core/utils/app_toast.dart';
import 'app_button.dart';

/// Modal dialog showing real-time progress (percentage + MB transferred)
/// and live terminal output logs for install, remove, and update tasks.
class TaskProgressModal extends ConsumerStatefulWidget {
  const TaskProgressModal({super.key});

  @override
  ConsumerState<TaskProgressModal> createState() => _TaskProgressModalState();
}

class _TaskProgressModalState extends ConsumerState<TaskProgressModal> {
  final ScrollController _scrollController = ScrollController();
  bool _autoClosing = false;
  bool _isCancelling = false;

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  void _scheduleAutoClose() {
    if (_autoClosing) return;
    _autoClosing = true;
    Future.delayed(const Duration(milliseconds: 700), () {
      if (mounted && Navigator.of(context).canPop()) {
        Navigator.of(context).pop();
      }
    });
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scrollController.hasClients) {
        _scrollController.jumpTo(_scrollController.position.maxScrollExtent);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final console = ref.watch(shellServiceProvider);
    final scheme = Theme.of(context).colorScheme;

    ref.listen<ConsoleState>(shellServiceProvider, (prev, next) {
      if (next.taskLogs.length != (prev?.taskLogs.length ?? 0)) {
        _scrollToBottom();
      }
      if (prev?.isRunning == true &&
          !next.isRunning &&
          next.lastExitCode == 0) {
        _scheduleAutoClose();
      }
    });

    final isRunning = console.isRunning;
    final exitCode = console.lastExitCode;
    final succeeded = !isRunning && exitCode == 0;
    final failed = !isRunning && exitCode != null && exitCode != 0;
    final pct = console.progress != null
        ? '${(console.progress! * 100).round()}%'
        : (isRunning ? 'Working...' : (succeeded ? '100%' : 'Stopped'));

    return PopScope(
      canPop: !isRunning,
      child: Dialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 640, maxHeight: 520),
        child: Padding(
          padding: const EdgeInsets.all(22),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Header
              Row(
                children: [
                  if (isRunning)
                    const SizedBox(
                      width: 22,
                      height: 22,
                      child: CircularProgressIndicator(strokeWidth: 2.5),
                    )
                  else if (succeeded)
                    const Icon(Icons.check_circle_rounded,
                        color: Colors.green, size: 24)
                  else
                    Icon(Icons.error_rounded, color: scheme.error, size: 24),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      console.activeLabel ?? 'Running Task',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context)
                          .textTheme
                          .titleMedium
                          ?.copyWith(fontWeight: FontWeight.w700),
                    ),
                  ),
                  if (console.taskLogs.isNotEmpty)
                    IconButton(
                      tooltip: 'Copy Logs',
                      icon: const Icon(Icons.copy_all_rounded, size: 18),
                      onPressed: () {
                        final text =
                            console.taskLogs.map((e) => e.message).join('\n');
                        Clipboard.setData(ClipboardData(text: text));
                        showAppToast(context, 'Logs copied');
                      },
                    ),
                ],
              ),
              const SizedBox(height: 16),

              // Real-time progress bar + MB readout
              ClipRRect(
                borderRadius: BorderRadius.circular(6),
                child: LinearProgressIndicator(
                  minHeight: 8,
                  value: console.progress,
                  color: failed ? scheme.error : scheme.primary,
                  backgroundColor: scheme.surfaceContainerHighest,
                ),
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Text(
                    console.progressLabel ??
                        (isRunning
                            ? 'Processing...'
                            : succeeded
                                ? 'Completed successfully'
                                : 'Failed (exit code ${exitCode ?? 1})'),
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: failed
                              ? scheme.error
                              : scheme.onSurfaceVariant,
                          fontWeight: FontWeight.w500,
                        ),
                  ),
                  const Spacer(),
                  Text(
                    pct,
                    style: Theme.of(context).textTheme.labelMedium?.copyWith(
                          fontWeight: FontWeight.w700,
                          color: failed ? scheme.error : scheme.primary,
                        ),
                  ),
                ],
              ),
              const SizedBox(height: 14),

              // Real-time output logs
              Expanded(
                child: Container(
                  width: double.infinity,
                  decoration: BoxDecoration(
                    color: const Color(0xFF0D1117),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: console.taskLogs.isEmpty
                      ? Center(
                          child: Text(
                            'Waiting for output...',
                            style: GoogleFonts.jetBrainsMono(
                              fontSize: 12,
                              color: Colors.white54,
                            ),
                          ),
                        )
                      : Scrollbar(
                          controller: _scrollController,
                          child: ListView.builder(
                            controller: _scrollController,
                            padding: const EdgeInsets.all(12),
                            itemCount: console.taskLogs.length,
                            itemBuilder: (context, index) {
                              final entry = console.taskLogs[index];
                              final style = _logStyleFor(entry);
                              return Padding(
                                padding: const EdgeInsets.symmetric(vertical: 1),
                                child: SelectableText(
                                  entry.message,
                                  style: style,
                                ),
                              );
                            },
                          ),
                        ),
                ),
              ),
              const SizedBox(height: 16),

              // Footer
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  if (isRunning)
                    AppButton(
                      label: _isCancelling ? 'Cancelling...' : 'Cancel',
                      icon: Icons.close_rounded,
                      variant: AppButtonVariant.outlined,
                      isPill: true,
                      isLoading: _isCancelling,
                      onPressed: _isCancelling
                          ? null
                          : () {
                              setState(() => _isCancelling = true);
                              ref
                                  .read(shellServiceProvider.notifier)
                                  .cancelActiveTask();
                            },
                    )
                  else
                    AppButton(
                      label: 'Done',
                      variant: AppButtonVariant.filled,
                      isPill: true,
                      onPressed: () => Navigator.of(context).pop(),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
      ),
    );
  }

  TextStyle _logStyleFor(ShellLogEntry entry) {
    final msg = entry.message;
    final lower = msg.toLowerCase();

    Color color = const Color(0xFFD0D7DE);
    FontWeight weight = FontWeight.w400;

    if (entry.isError ||
        msg.startsWith('✗') ||
        lower.contains('error:') ||
        lower.contains('failed')) {
      color = const Color(0xFFF85149);
      weight = FontWeight.w500;
    } else if (msg.startsWith('✓') ||
        lower.contains('completed with exit code 0') ||
        lower.contains('100%')) {
      color = const Color(0xFF3FB950);
      weight = FontWeight.w600;
    } else if (entry.isCommand || msg.startsWith(r'$ ')) {
      color = const Color(0xFF58A6FF);
      weight = FontWeight.w600;
    } else if (msg.startsWith(':: ')) {
      color = const Color(0xFFBC8CFF);
      weight = FontWeight.w600;
    } else if (lower.contains('warning:') || lower.startsWith('warn')) {
      color = const Color(0xFFD29922);
      weight = FontWeight.w500;
    } else if (lower.contains('total download size') ||
        lower.contains('total installed size') ||
        lower.contains('mib') ||
        lower.contains('mb')) {
      color = const Color(0xFF79C0FF);
    } else if (RegExp(r'^\(\s*\d+/\d+\)').hasMatch(msg) ||
        lower.startsWith('downloading') ||
        lower.startsWith('installing') ||
        lower.startsWith('removing') ||
        lower.startsWith('upgrading')) {
      color = const Color(0xFFA5D6FF);
    }

    return GoogleFonts.jetBrainsMono(
      fontSize: 12,
      height: 1.45,
      color: color,
      fontWeight: weight,
    );
  }
}
