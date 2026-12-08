import 'dart:io';

import 'package:desktop_drop/desktop_drop.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;

import '../../core/services/settings_service.dart';
import '../../core/services/shell_service.dart';
import '../../core/utils/app_toast.dart';
import '../../shared/widgets/app_button.dart';
import '../../shared/widgets/local_icon_image.dart';
import '../../shared/widgets/source_filter_dropdown.dart';
import '../appimage/appimage_service.dart';
import '../tarball/tarball_service.dart';

class LocalInstallerScreen extends ConsumerStatefulWidget {
  const LocalInstallerScreen({super.key});

  @override
  ConsumerState<LocalInstallerScreen> createState() =>
      _LocalInstallerScreenState();
}

class _LocalInstallerScreenState extends ConsumerState<LocalInstallerScreen> {
  bool _isDragging = false;
  bool _isInspecting = false;
  bool _isInstalling = false;

  AppImageInspection? _appImageInspection;
  TarballInspection? _tarballInspection;

  final TextEditingController _nameController = TextEditingController();
  final TextEditingController _commentController = TextEditingController();
  final TextEditingController _categoriesController = TextEditingController();
  final TextEditingController _githubRepoController = TextEditingController();
  final TextEditingController _execController = TextEditingController();
  bool _createSymlink = true;

  @override
  void initState() {
    super.initState();
    _createSymlink = ref.read(settingsProvider).createBinSymlink;
  }

  @override
  void dispose() {
    _nameController.dispose();
    _commentController.dispose();
    _categoriesController.dispose();
    _githubRepoController.dispose();
    _execController.dispose();
    super.dispose();
  }

  Future<void> _handleFile(String filePath) async {
    final lower = filePath.toLowerCase();
    final shell = ref.read(shellServiceProvider.notifier);

    if (!lower.endsWith('.appimage') &&
        !TarballService.isSupportedArchive(filePath)) {
      showAppToast(
        context,
        'Unsupported file. Drop a .AppImage or .tar.gz / .tar.xz / .tar.zst archive.',
      );
      return;
    }

    setState(() {
      _isInspecting = true;
      _appImageInspection = null;
      _tarballInspection = null;
    });

    shell.setExpanded(true);
    shell.appendLog('Inspecting ${p.basename(filePath)}...', isCommand: true);

    try {
      if (lower.endsWith('.appimage')) {
        final result = await ref.read(appImageServiceProvider).inspect(filePath);
        if (!mounted) return;
        setState(() {
          _appImageInspection = result;
          _nameController.text = result.appName;
          _commentController.text = result.comment;
          _categoriesController.text = result.categories;
          _githubRepoController.clear();
          _isInspecting = false;
        });
        shell.appendLog(
          'Detected AppImage "${result.appName}"'
          '${result.extractedIconPath != null ? ' (icon extracted)' : ' (no icon found)'}',
        );
      } else {
        final result = await ref.read(tarballServiceProvider).inspect(filePath);
        if (!mounted) return;
        setState(() {
          _tarballInspection = result;
          _nameController.text = result.appName;
          _commentController.text = result.comment;
          _categoriesController.text = result.categories;
          _githubRepoController.clear();
          final rawExec = result.detectedExecutable;
          _execController.text = rawExec != null &&
                  p.isWithin(result.extractedRoot, rawExec)
              ? p.relative(rawExec, from: result.extractedRoot)
              : (rawExec ?? '');
          _isInspecting = false;
        });
        shell.appendLog(
          'Extracted tarball "${result.appName}"'
          '${result.detectedExecutable != null ? ' · Binary: ${p.basename(result.detectedExecutable!)}' : ''}'
          '${result.detectedIcon != null ? ' · Icon: ${p.basename(result.detectedIcon!)}' : ''}',
        );
      }
    } catch (e) {
      if (!mounted) return;
      setState(() => _isInspecting = false);
      shell.appendLog('Inspection failed: $e', isError: true);
    }
  }

  static const MethodChannel _linuxPickerChannel =
      MethodChannel('archdeck/file_picker');

  Future<void> _pickFile() async {
    String? path;
    if (!kIsWeb && Platform.isLinux) {
      try {
        path = await _linuxPickerChannel.invokeMethod<String>(
          'pickLocalPackage',
        );
      } catch (_) {}
    } else {
      try {
        final result = await FilePicker.platform.pickFiles(
          type: FileType.custom,
          allowedExtensions: [
            'AppImage',
            'appimage',
            'gz',
            'xz',
            'zst',
            'bz2',
            'tgz',
            'txz',
            'tar',
          ],
        );
        path = result?.files.single.path;
      } catch (_) {}
    }
    if (path != null && path.isNotEmpty) {
      await _handleFile(path);
    }
  }

  Future<void> _install() async {
    final settings = ref.read(settingsProvider);
    final appName = _nameController.text.trim();
    if (appName.isEmpty) return;

    setState(() => _isInstalling = true);
    try {
      if (_appImageInspection != null) {
        await ref.read(appImageServiceProvider).install(
              inspection: _appImageInspection!,
              appName: appName,
              appImageDir: settings.appImageDir,
              comment: _commentController.text.trim(),
              categories: _categoriesController.text.trim().isEmpty
                  ? 'Utility;'
                  : _categoriesController.text.trim(),
              githubRepo: _githubRepoController.text.trim(),
            );
      } else if (_tarballInspection != null) {
        if (_execController.text.trim().isEmpty) {
          showAppToast(context, 'Please specify the main executable path.');
          setState(() => _isInstalling = false);
          return;
        }
        await ref.read(tarballServiceProvider).install(
              inspection: _tarballInspection!,
              appName: appName,
              installBaseDir: settings.appImageDir,
              executableRelativeOrAbs: _execController.text.trim(),
              comment: _commentController.text.trim(),
              categories: _categoriesController.text.trim().isEmpty
                  ? 'Utility;'
                  : _categoriesController.text.trim(),
              createBinSymlink: _createSymlink,
              githubRepo: _githubRepoController.text.trim(),
            );
      }

      if (!mounted) return;
      showAppToast(
        context,
        '$appName integrated into ${settings.appImageDir} and KDE Application Menu!',
      );
      setState(() {
        _appImageInspection = null;
        _tarballInspection = null;
        _isInstalling = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _isInstalling = false);
      showAppToast(context, 'Installation failed: $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(28, 22, 28, 18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Local Installer',
            style: Theme.of(context)
                .textTheme
                .headlineSmall
                ?.copyWith(fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 16),
          Expanded(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(
                  flex: 5,
                  child: DropTarget(
                    onDragEntered: (_) => setState(() => _isDragging = true),
                    onDragExited: (_) => setState(() => _isDragging = false),
                    onDragDone: (details) {
                      setState(() => _isDragging = false);
                      if (details.files.isNotEmpty) {
                        _handleFile(details.files.first.path);
                      }
                    },
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 160),
                      decoration: BoxDecoration(
                        color: _isDragging
                            ? scheme.primaryContainer.withValues(alpha: 0.35)
                            : scheme.surfaceContainerLow,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(
                          color: _isDragging
                              ? scheme.primary
                              : scheme.outlineVariant.withValues(alpha: 0.24),
                        ),
                      ),
                      child: Center(
                        child: _isInspecting
                            ? const Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  CircularProgressIndicator(),
                                  SizedBox(height: 16),
                                  Text('Extracting metadata & icons...'),
                                ],
                              )
                            : Padding(
                                padding: const EdgeInsets.all(32),
                                child: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(
                                      Icons.drive_folder_upload_rounded,
                                      size: 48,
                                      color: _isDragging
                                          ? scheme.primary
                                          : scheme.onSurfaceVariant,
                                    ),
                                    const SizedBox(height: 14),
                                    Text(
                                      'Drop .AppImage or .tar.* here',
                                      style: Theme.of(context)
                                          .textTheme
                                          .titleMedium
                                          ?.copyWith(
                                              fontWeight: FontWeight.w600),
                                    ),
                                    const SizedBox(height: 6),
                                    Text(
                                      'Supports .AppImage, .tar.gz, .tar.xz, .tar.zst, .tar.bz2',
                                      style: Theme.of(context)
                                          .textTheme
                                          .bodySmall
                                          ?.copyWith(
                                              color: scheme.onSurfaceVariant),
                                    ),
                                    const SizedBox(height: 18),
                                    AppButton(
                                      label: 'Browse Local File',
                                      icon: Icons.folder_open_rounded,
                                      variant: AppButtonVariant.outlined,
                                      onPressed: _pickFile,
                                    ),
                                  ],
                                ),
                              ),
                      ),
                    ),
                  ),
                ),
                if (_appImageInspection != null ||
                    _tarballInspection != null) ...[
                  const SizedBox(width: 20),
                  Expanded(
                    flex: 6,
                    child: Card(
                      child: Padding(
                        padding: const EdgeInsets.all(20),
                        child: SingleChildScrollView(
                          child: _buildInspectionForm(scheme),
                        ),
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  static const List<SourceFilterOption<String>> _categoryOptions = [
    SourceFilterOption(
      value: 'Utility;',
      label: 'Utility',
      icon: Icons.build_outlined,
    ),
    SourceFilterOption(
      value: 'Development;',
      label: 'Development',
      icon: Icons.code_rounded,
    ),
    SourceFilterOption(
      value: 'Network;',
      label: 'Internet',
      icon: Icons.public_rounded,
    ),
    SourceFilterOption(
      value: 'Graphics;',
      label: 'Graphics',
      icon: Icons.palette_outlined,
    ),
    SourceFilterOption(
      value: 'AudioVideo;',
      label: 'Multimedia',
      icon: Icons.play_circle_outline_rounded,
    ),
    SourceFilterOption(
      value: 'Office;',
      label: 'Office',
      icon: Icons.description_outlined,
    ),
    SourceFilterOption(
      value: 'System;',
      label: 'System',
      icon: Icons.settings_suggest_outlined,
    ),
    SourceFilterOption(
      value: 'Game;',
      label: 'Gaming',
      icon: Icons.sports_esports_outlined,
    ),
  ];

  Widget _buildFieldLabel(String text, ColorScheme scheme) {
    return Padding(
      padding: const EdgeInsets.only(left: 2, bottom: 6),
      child: Text(
        text,
        style: Theme.of(context).textTheme.labelMedium?.copyWith(
              color: scheme.onSurfaceVariant,
              fontWeight: FontWeight.w600,
            ),
      ),
    );
  }

  Widget _buildInspectionForm(ColorScheme scheme) {
    final isAppImage = _appImageInspection != null;
    final iconPath = isAppImage
        ? _appImageInspection!.extractedIconPath
        : _tarballInspection!.detectedIcon;

    final trimmedCat = _categoriesController.text.trim();
    final currentCategory = _categoryOptions.any((o) => o.value == trimmedCat)
        ? trimmedCat
        : 'Utility;';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            _buildIconPreview(iconPath, scheme),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    _nameController.text.trim().isNotEmpty
                        ? _nameController.text.trim()
                        : (isAppImage ? 'AppImage Ready' : 'Archive Ready'),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context)
                        .textTheme
                        .titleLarge
                        ?.copyWith(fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    '${isAppImage ? 'AppImage' : 'Archive'} · ${p.basename(isAppImage ? _appImageInspection!.sourcePath : _tarballInspection!.sourcePath)}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context)
                        .textTheme
                        .bodySmall
                        ?.copyWith(color: scheme.onSurfaceVariant),
                  ),
                ],
              ),
            ),
            IconButton(
              tooltip: 'Discard',
              onPressed: () {
                setState(() {
                  _appImageInspection = null;
                  _tarballInspection = null;
                });
              },
              icon: const Icon(Icons.close_rounded),
            ),
          ],
        ),
        const SizedBox(height: 20),
        _buildFieldLabel('Application Name', scheme),
        TextField(
          controller: _nameController,
          onChanged: (_) => setState(() {}),
          decoration: const InputDecoration(
            hintText: 'e.g. Postman',
            prefixIcon: Icon(Icons.badge_outlined, size: 20),
          ),
        ),
        const SizedBox(height: 14),
        _buildFieldLabel('Description (optional)', scheme),
        TextField(
          controller: _commentController,
          decoration: const InputDecoration(
            hintText: 'Short summary for the application menu',
            prefixIcon: Icon(Icons.notes_rounded, size: 20),
          ),
        ),
        const SizedBox(height: 14),
        _buildFieldLabel('Category', scheme),
        SourceFilterDropdown<String>(
          height: 50,
          expanded: true,
          borderRadius: 12,
          value: currentCategory,
          options: _categoryOptions,
          onChanged: (val) => setState(() => _categoriesController.text = val),
        ),
        const SizedBox(height: 14),
        if (!isAppImage) ...[
          _buildFieldLabel('Main Executable', scheme),
          TextField(
            controller: _execController,
            decoration: const InputDecoration(
              hintText: 'Relative path inside archive',
              prefixIcon: Icon(Icons.terminal_rounded, size: 20),
            ),
          ),
          const SizedBox(height: 14),
          Material(
            color: scheme.surfaceContainerHigh,
            borderRadius: BorderRadius.circular(12),
            clipBehavior: Clip.antiAlias,
            child: SwitchListTile(
              value: _createSymlink,
              onChanged: (v) => setState(() => _createSymlink = v),
              title: const Text('Add CLI command to ~/.local/bin'),
              subtitle: Text(
                'Launch from terminal using the app name',
                style: Theme.of(context)
                    .textTheme
                    .bodySmall
                    ?.copyWith(color: scheme.onSurfaceVariant),
              ),
              contentPadding:
                  const EdgeInsets.symmetric(horizontal: 14, vertical: 2),
            ),
          ),
          const SizedBox(height: 14),
        ],
        _buildFieldLabel('GitHub Repo for Updates (optional)', scheme),
        TextField(
          controller: _githubRepoController,
          decoration: const InputDecoration(
            hintText: 'owner/repo (e.g. obsidianmd/obsidian-releases)',
            prefixIcon: Icon(Icons.sync_rounded, size: 20),
          ),
        ),
        const SizedBox(height: 20),
        AppButton(
          label: _isInstalling ? 'Installing...' : 'Install Application',
          icon: Icons.download_rounded,
          isLoading: _isInstalling,
          isPill: true,
          expanded: true,
          padding: const EdgeInsets.symmetric(vertical: 14),
          onPressed: _install,
        ),
      ],
    );
  }

  Widget _buildIconPreview(String? iconPath, ColorScheme scheme) {
    final widget = buildLocalIconWidget(iconPath, width: 56, height: 56);
    if (widget != null) return widget;
    return Container(
      width: 56,
      height: 56,
      decoration: BoxDecoration(
        color: scheme.primaryContainer,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Icon(Icons.apps_rounded, size: 30, color: scheme.primary),
    );
  }
}

/// Built-in Material 3 file browser fallback when `zenity` / `kdialog` is absent.
class _LocalFileBrowserDialog extends StatefulWidget {
  const _LocalFileBrowserDialog();

  @override
  State<_LocalFileBrowserDialog> createState() =>
      _LocalFileBrowserDialogState();
}

class _LocalFileBrowserDialogState extends State<_LocalFileBrowserDialog> {
  late Directory _currentDir;
  List<FileSystemEntity> _entries = const [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    final home = Platform.environment['HOME'] ?? '/';
    final downloads = Directory(p.join(home, 'Downloads'));
    _currentDir = downloads.existsSync() ? downloads : Directory(home);
    _loadDir();
  }

  Future<void> _loadDir() async {
    setState(() => _loading = true);
    final dirs = <Directory>[];
    final files = <File>[];

    try {
      await for (final e in _currentDir.list(followLinks: false)) {
        final name = p.basename(e.path);
        if (name.startsWith('.')) continue;
        if (e is Directory) {
          dirs.add(e);
        } else if (e is File) {
          final lower = name.toLowerCase();
          if (lower.endsWith('.appimage') ||
              TarballService.isSupportedArchive(e.path)) {
            files.add(e);
          }
        }
      }
    } catch (_) {}

    dirs.sort((a, b) => p.basename(a.path).compareTo(p.basename(b.path)));
    files.sort((a, b) => p.basename(a.path).compareTo(p.basename(b.path)));

    if (!mounted) return;
    setState(() {
      _entries = [...dirs, ...files];
      _loading = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final parent = _currentDir.parent;
    final canGoUp = parent.path != _currentDir.path;

    return Dialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 560, maxHeight: 480),
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(Icons.folder_open_rounded, color: scheme.primary),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'Select AppImage or Archive',
                      style: Theme.of(context)
                          .textTheme
                          .titleMedium
                          ?.copyWith(fontWeight: FontWeight.w700),
                    ),
                  ),
                  IconButton(
                    tooltip: 'Close',
                    icon: const Icon(Icons.close_rounded),
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  IconButton(
                    tooltip: 'Parent Folder',
                    icon: const Icon(Icons.arrow_upward_rounded, size: 18),
                    onPressed: canGoUp
                        ? () {
                            _currentDir = parent;
                            _loadDir();
                          }
                        : null,
                  ),
                  Expanded(
                    child: Text(
                      _currentDir.path,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                            color: scheme.onSurfaceVariant,
                          ),
                    ),
                  ),
                ],
              ),
              const Divider(height: 12),
              Expanded(
                child: _loading
                    ? const Center(child: CircularProgressIndicator())
                    : _entries.isEmpty
                        ? Center(
                            child: Text(
                              'No .AppImage or .tar.* files in this folder',
                              style: Theme.of(context)
                                  .textTheme
                                  .bodyMedium
                                  ?.copyWith(color: scheme.onSurfaceVariant),
                            ),
                          )
                        : ListView.builder(
                            itemCount: _entries.length,
                            itemBuilder: (ctx, i) {
                              final entity = _entries[i];
                              final isDir = entity is Directory;
                              final name = p.basename(entity.path);
                              return ListTile(
                                dense: true,
                                leading: Icon(
                                  isDir
                                      ? Icons.folder_outlined
                                      : Icons.insert_drive_file_outlined,
                                  color: isDir
                                      ? scheme.primary
                                      : scheme.secondary,
                                ),
                                title: Text(
                                  name,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                                onTap: () {
                                  if (isDir) {
                                    _currentDir = entity;
                                    _loadDir();
                                  } else {
                                    Navigator.of(context).pop(entity.path);
                                  }
                                },
                              );
                            },
                          ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
