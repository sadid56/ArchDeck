import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../core/services/shell_service.dart';

class LiveConsoleDrawer extends ConsumerStatefulWidget {
  const LiveConsoleDrawer({super.key});

  @override
  ConsumerState<LiveConsoleDrawer> createState() => _LiveConsoleDrawerState();
}

class _LiveConsoleDrawerState extends ConsumerState<LiveConsoleDrawer> {
  final ScrollController _scrollController = ScrollController();

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scrollController.hasClients) {
        _scrollController.animateTo(
          _scrollController.position.maxScrollExtent,
          duration: const Duration(milliseconds: 120),
          curve: Curves.easeOut,
        );
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final console = ref.watch(shellServiceProvider);
    final notifier = ref.read(shellServiceProvider.notifier);
    final scheme = Theme.of(context).colorScheme;

    ref.listen<ConsoleState>(shellServiceProvider, (prev, next) {
      if (next.logs.length != (prev?.logs.length ?? 0) && next.isExpanded) {
        _scrollToBottom();
      }
    });

    return Material(
      color: scheme.surfaceContainerLow,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Divider(height: 1),
          InkWell(
            onTap: notifier.toggleExpanded,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              child: Row(
                children: [
                  if (console.isRunning)
                    const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  else
                    Icon(
                      console.lastExitCode == null
                          ? Icons.terminal_rounded
                          : console.lastExitCode == 0
                              ? Icons.check_circle_outline_rounded
                              : Icons.error_outline_rounded,
                      size: 18,
                      color: console.lastExitCode == null
                          ? scheme.onSurfaceVariant
                          : console.lastExitCode == 0
                              ? Colors.green
                              : scheme.error,
                    ),
                  const SizedBox(width: 10),
                  Text(
                    console.isRunning
                        ? (console.activeLabel ?? 'Running command...')
                        : 'Live Console Output',
                    style: Theme.of(context).textTheme.labelLarge?.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                  ),
                  const SizedBox(width: 8),
                  if (console.logs.isNotEmpty)
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 8, vertical: 2),
                      decoration: BoxDecoration(
                        color: scheme.surfaceContainerHighest,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Text(
                        '${console.logs.length} lines',
                        style: Theme.of(context).textTheme.labelSmall,
                      ),
                    ),
                  const Spacer(),
                  if (console.logs.isNotEmpty) ...[
                    IconButton(
                      tooltip: 'Copy Logs',
                      icon: const Icon(Icons.copy_all_rounded, size: 18),
                      visualDensity: VisualDensity.compact,
                      onPressed: () {
                        final text =
                            console.logs.map((e) => e.message).join('\n');
                        Clipboard.setData(ClipboardData(text: text));
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                              content: Text('Console logs copied to clipboard')),
                        );
                      },
                    ),
                    IconButton(
                      tooltip: 'Clear Logs',
                      icon: const Icon(Icons.delete_sweep_outlined, size: 18),
                      visualDensity: VisualDensity.compact,
                      onPressed: notifier.clearLogs,
                    ),
                  ],
                  Icon(
                    console.isExpanded
                        ? Icons.keyboard_arrow_down_rounded
                        : Icons.keyboard_arrow_up_rounded,
                  ),
                ],
              ),
            ),
          ),
          AnimatedContainer(
            duration: const Duration(milliseconds: 200),
            curve: Curves.easeInOut,
            height: console.isExpanded ? 230 : 0,
            width: double.infinity,
            color: const Color(0xFF0D1117),
            child: console.isExpanded
                ? console.logs.isEmpty
                    ? Center(
                        child: Text(
                          'No output yet. Package installs, AUR builds, and updates stream here.',
                          style: GoogleFonts.jetBrainsMono(
                            fontSize: 12,
                            color: Colors.white54,
                          ),
                        ),
                      )
                    : ListView.builder(
                        controller: _scrollController,
                        padding: const EdgeInsets.all(12),
                        itemCount: console.logs.length,
                        itemBuilder: (context, index) {
                          final entry = console.logs[index];
                          Color color = const Color(0xFFE6EDF3);
                          if (entry.isCommand) {
                            color = const Color(0xFF58A6FF);
                          } else if (entry.isError) {
                            color = const Color(0xFFF85149);
                          }
                          return Text(
                            entry.message,
                            style: GoogleFonts.jetBrainsMono(
                              fontSize: 12,
                              height: 1.45,
                              color: color,
                              fontWeight: entry.isCommand
                                  ? FontWeight.w600
                                  : FontWeight.w400,
                            ),
                          );
                        },
                      )
                : null,
          ),
        ],
      ),
    );
  }
}
