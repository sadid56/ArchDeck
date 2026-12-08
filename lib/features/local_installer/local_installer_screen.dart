import 'package:desktop_drop/desktop_drop.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;

import '../../core/services/settings_service.dart';
import '../../core/services/shell_service.dart';
import '../../shared/widgets/local_icon_image.dart';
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
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Unsupported file. Drop a .AppImage or .tar.gz / .tar.xz / .tar.zst archive.',
          ),
        ),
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
          _execController.text = result.detectedExecutable ?? '';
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

  Future<void> _pickFile() async {
    final result = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['AppImage', 'appimage', 'gz', 'xz', 'zst', 'bz2', 'tgz', 'txz', 'tar'],
    );
    final path = result?.files.single.path;
    if (path != null) {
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
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Please specify the main executable path.'),
            ),
          );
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
            );
      }

      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            '$appName integrated into ${settings.appImageDir} and KDE Application Menu!',
          ),
        ),
      );
      setState(() {
        _appImageInspection = null;
        _tarballInspection = null;
        _isInstalling = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _isInstalling = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Installation failed: $e')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 20, 24, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Local Installer',
            style: Theme.of(context)
                .textTheme
                .titleLarge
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
                                    OutlinedButton.icon(
                                      onPressed: _pickFile,
                                      icon: const Icon(Icons.folder_open_rounded,
                                          size: 18),
                                      label: const Text('Browse Local File'),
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

  Widget _buildInspectionForm(ColorScheme scheme) {
    final isAppImage = _appImageInspection != null;
    final iconPath = isAppImage
        ? _appImageInspection!.extractedIconPath
        : _tarballInspection!.detectedIcon;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            _buildIconPreview(iconPath, scheme),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    isAppImage ? 'AppImage Ready' : 'Tarball Archive Ready',
                    style: Theme.of(context)
                        .textTheme
                        .titleLarge
                        ?.copyWith(fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    p.basename(isAppImage
                        ? _appImageInspection!.sourcePath
                        : _tarballInspection!.sourcePath),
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
        TextField(
          controller: _nameController,
          decoration: const InputDecoration(
            labelText: 'Application Name',
            prefixIcon: Icon(Icons.badge_outlined),
          ),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _commentController,
          decoration: const InputDecoration(
            labelText: 'Description / Comment',
            prefixIcon: Icon(Icons.notes_rounded),
          ),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _categoriesController,
          decoration: const InputDecoration(
            labelText: 'Freedesktop Categories',
            hintText: 'Utility;Development;',
            prefixIcon: Icon(Icons.category_outlined),
          ),
        ),
        const SizedBox(height: 12),
        if (isAppImage)
          TextField(
            controller: _githubRepoController,
            decoration: const InputDecoration(
              labelText: 'GitHub Repo for Auto-Updates (optional)',
              hintText: 'owner/repo (e.g. obsidianmd/obsidian-releases)',
              prefixIcon: Icon(Icons.sync_rounded),
            ),
          )
        else ...[
          TextField(
            controller: _execController,
            decoration: const InputDecoration(
              labelText: 'Detected Main Executable',
              prefixIcon: Icon(Icons.terminal_rounded),
            ),
          ),
          const SizedBox(height: 8),
          SwitchListTile(
            value: _createSymlink,
            onChanged: (v) => setState(() => _createSymlink = v),
            title: const Text('Create CLI symlink in ~/.local/bin'),
            contentPadding: EdgeInsets.zero,
          ),
        ],
        const SizedBox(height: 20),
        SizedBox(
          width: double.infinity,
          child: FilledButton.icon(
            onPressed: _isInstalling ? null : _install,
            icon: _isInstalling
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.install_desktop_rounded),
            label: Text(
              _isInstalling
                  ? 'Integrating Application...'
                  : 'Integrate & Create Desktop Entry',
            ),
            style: FilledButton.styleFrom(
              padding: const EdgeInsets.symmetric(vertical: 16),
            ),
          ),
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
