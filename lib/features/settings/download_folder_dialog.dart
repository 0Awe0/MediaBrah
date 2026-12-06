import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../../core/engine/download_paths.dart';
import '../../core/theme/cassette_theme.dart';
import '../../core/theme/cassette_tokens.dart';

/// Shows the download-folder chooser. Returns the chosen path, an empty string
/// to reset to the platform default, or null when cancelled.
Future<String?> showDownloadFolderDialog(
  BuildContext context, {
  required String? current,
}) async {
  final suggestions = await _folderSuggestions();
  if (!context.mounted) return null;

  return showDialog<String>(
    context: context,
    builder: (dialogContext) =>
        _FolderDialog(current: current, suggestions: suggestions),
  );
}

Future<Map<String, String>> _folderSuggestions() async {
  final defaultDir = DownloadPaths.defaultDirectory;
  final suggestions = <String, String>{};
  if (defaultDir != null) {
    suggestions[defaultDir] = Platform.isAndroid
        ? 'Default folder'
        : p.basename(defaultDir);
  }

  if (Platform.isWindows) {
    final home =
        Platform.environment['USERPROFILE'] ?? Platform.environment['HOME'];
    if (home != null && home.isNotEmpty) {
      suggestions[p.join(home, 'Videos', DownloadPaths.appFolderName)] =
          'Videos';
      suggestions[p.join(home, 'Documents', DownloadPaths.appFolderName)] =
          'Documents';
    }
  }

  if (Platform.isAndroid) {
    for (final path in await DownloadPaths.androidRemovableDirectories()) {
      suggestions[path] = 'SD card / removable storage';
    }
    try {
      final dirs = await getExternalStorageDirectories(
        type: StorageDirectory.music,
      );
      for (final dir in dirs ?? const <Directory>[]) {
        suggestions.putIfAbsent(dir.path, () => 'App music folder');
      }
    } catch (_) {
      // External storage may be unavailable; the browser still works.
    }
    // Keep the app's internal directory available as an alternative.
    try {
      final appDir = await getApplicationDocumentsDirectory();
      suggestions.putIfAbsent(
        p.join(appDir.path, DownloadPaths.appFolderName),
        () => 'Internal storage',
      );
    } catch (_) {}
  }

  return suggestions;
}

/// The best existing folder to open the browser at.
String _startPath(String? current, Iterable<String> suggestions) {
  final candidates = <String?>[
    current,
    DownloadPaths.defaultDirectory,
    ...suggestions,
  ];
  for (final candidate in candidates) {
    if (candidate == null || candidate.trim().isEmpty) continue;
    try {
      if (Directory(candidate).existsSync()) return candidate;
    } catch (_) {}
  }
  if (Platform.isWindows) {
    final home =
        Platform.environment['USERPROFILE'] ?? Platform.environment['HOME'];
    if (home != null && home.isNotEmpty) return home;
  }
  if (Platform.isAndroid) {
    for (final root in ['/storage/emulated/0', '/storage', '/']) {
      try {
        if (Directory(root).existsSync()) return root;
      } catch (_) {}
    }
  }
  return Directory.current.path;
}

class _FolderDialog extends StatefulWidget {
  const _FolderDialog({required this.current, required this.suggestions});

  final String? current;
  final Map<String, String> suggestions;

  @override
  State<_FolderDialog> createState() => _FolderDialogState();
}

class _FolderDialogState extends State<_FolderDialog> {
  late final TextEditingController _controller = TextEditingController(
    text: widget.current ?? '',
  );
  bool _checking = false;
  String? _error;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _browse() async {
    final typed = _controller.text.trim();
    final start = _startPath(
      typed.isEmpty ? widget.current : typed,
      widget.suggestions.keys,
    );
    final chosen = await showDialog<String>(
      context: context,
      builder: (_) => _FolderBrowserDialog(
        initialPath: start,
        suggestions: widget.suggestions,
      ),
    );
    if (chosen != null && mounted) {
      setState(() {
        _controller.text = chosen;
        _error = null;
      });
    }
  }

  Future<void> _submit(String value) async {
    if (_checking) return;
    final path = value.trim();
    if (path.isEmpty) {
      Navigator.of(context).pop('');
      return;
    }
    if (!p.isAbsolute(path)) {
      setState(() => _error = 'Enter a full folder path.');
      return;
    }
    setState(() {
      _checking = true;
      _error = null;
    });
    try {
      await DownloadPaths.checkWritableDirectory(path);
      if (mounted && ModalRoute.of(context)?.isCurrent == true) {
        Navigator.of(context).pop(path);
      }
    } on FileSystemException {
      if (mounted) {
        setState(() {
          _error = 'This folder is unavailable or not writable.';
        });
      }
    } finally {
      if (mounted) setState(() => _checking = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.cassette;
    final current = widget.current;

    return AlertDialog(
      title: const Text('Where should tapes land?'),
      content: SizedBox(
        width: 480,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (widget.suggestions.isNotEmpty) ...[
                for (final MapEntry(key: path, value: label)
                    in widget.suggestions.entries)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    selected: path == current,
                    leading: Icon(
                      Icons.folder_rounded,
                      color: path == current ? c.accent : c.inkMuted,
                    ),
                    title: Text(label),
                    subtitle: Text(
                      path,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    trailing: path == current
                        ? Icon(Icons.check_rounded, color: c.accent)
                        : null,
                    onTap: _checking ? null : () => _submit(path),
                  ),
                const SizedBox(height: CassetteSpace.sm),
                const Divider(height: 1),
                const SizedBox(height: CassetteSpace.sm),
              ],
              TextField(
                controller: _controller,
                decoration: InputDecoration(
                  labelText: 'Folder path',
                  hintText: Platform.isWindows
                      ? r'C:\Users\you\Media\MediaBrah'
                      : null,
                  errorText: _error,
                ),
                enabled: !_checking,
                onSubmitted: _submit,
              ),
              const SizedBox(height: CassetteSpace.sm),
              Wrap(
                spacing: CassetteSpace.sm,
                runSpacing: CassetteSpace.xs,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  OutlinedButton.icon(
                    onPressed: _checking ? null : _browse,
                    icon: const Icon(Icons.folder_open_rounded, size: 18),
                    label: const Text('Browse folders'),
                  ),
                  if (Platform.isAndroid)
                    Text(
                      'A mounted SD card uses MediaBrah’s folder on the card.',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                ],
              ),
              const SizedBox(height: CassetteSpace.xs),
              Text(
                'Leave blank to reset to the default folder.',
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _checking ? null : () => _submit(''),
          child: const Text('Use default'),
        ),
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: _checking ? null : () => _submit(_controller.text),
          child: const Text('Use this folder'),
        ),
      ],
    );
  }
}

/// A small file-manager style folder picker built on `dart:io` so it works on
/// Windows and Android without a platform plugin.
class _FolderBrowserDialog extends StatefulWidget {
  const _FolderBrowserDialog({
    required this.initialPath,
    required this.suggestions,
  });

  final String initialPath;
  final Map<String, String> suggestions;

  @override
  State<_FolderBrowserDialog> createState() => _FolderBrowserDialogState();
}

class _FolderBrowserDialogState extends State<_FolderBrowserDialog> {
  late String _path = widget.initialPath;
  List<String> _directories = const [];
  List<String> _drives = const [];
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load(_path);
  }

  Future<void> _load(String path) async {
    final normalized = p.normalize(path);
    setState(() {
      _path = normalized;
      _loading = true;
      _error = null;
    });

    final directories = <String>[];
    String? error;
    try {
      await for (final entity in Directory(
        normalized,
      ).list(followLinks: false)) {
        if (entity is Directory) directories.add(entity.path);
      }
    } on FileSystemException catch (e) {
      error = e.message;
    } catch (e) {
      error = e.toString();
    }

    directories.sort(
      (a, b) =>
          p.basename(a).toLowerCase().compareTo(p.basename(b).toLowerCase()),
    );

    if (!mounted || _path != normalized) return;
    setState(() {
      _directories = directories;
      _drives = Platform.isWindows ? _windowsDrives() : const [];
      _error = error;
      _loading = false;
    });
  }

  List<String> _windowsDrives() {
    final drives = <String>[];
    for (var code = 'A'.codeUnitAt(0); code <= 'Z'.codeUnitAt(0); code++) {
      final root = '${String.fromCharCode(code)}:\\';
      try {
        if (Directory(root).existsSync()) drives.add(root);
      } catch (_) {}
    }
    return drives;
  }

  String? get _parent {
    final parent = p.dirname(_path);
    return parent == _path ? null : parent;
  }

  Future<void> _createFolder() async {
    final name = await showDialog<String>(
      context: context,
      builder: (dialogContext) {
        final controller = TextEditingController();
        return AlertDialog(
          title: const Text('New folder'),
          content: TextField(
            controller: controller,
            autofocus: true,
            decoration: const InputDecoration(labelText: 'Folder name'),
            onSubmitted: (value) => Navigator.of(dialogContext).pop(value),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () =>
                  Navigator.of(dialogContext).pop(controller.text.trim()),
              child: const Text('Create'),
            ),
          ],
        );
      },
    );
    if (name == null || name.isEmpty) return;
    final target = p.join(_path, name);
    try {
      await Directory(target).create(recursive: true);
      await _load(target);
    } catch (e) {
      if (mounted) setState(() => _error = 'Could not create folder: $e');
    }
  }

  Future<void> _selectFolder() async {
    final path = _path;
    try {
      await DownloadPaths.checkWritableDirectory(path);
      if (mounted) Navigator.of(context).pop(path);
    } on FileSystemException {
      if (mounted) {
        setState(
          () => _error = 'This folder is not writable. Choose an accessible MediaBrah folder.',
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.cassette;
    final parent = _parent;

    return AlertDialog(
      title: const Text('Choose a folder'),
      content: SizedBox(
        width: double.maxFinite,
        height: 380,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              padding: const EdgeInsets.symmetric(
                horizontal: CassetteSpace.sm,
                vertical: CassetteSpace.xs,
              ),
              decoration: BoxDecoration(
                color: c.surfaceAlt,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: c.outline),
              ),
              child: Row(
                children: [
                  Icon(Icons.folder_rounded, size: 18, color: c.accent),
                  const SizedBox(width: CassetteSpace.sm),
                  Expanded(
                    child: Text(
                      _path,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: CassetteSpace.sm),
            Wrap(
              spacing: CassetteSpace.xs,
              runSpacing: CassetteSpace.xxs,
              children: [
                if (parent != null)
                  ActionChip(
                    avatar: const Icon(Icons.arrow_upward_rounded, size: 16),
                    label: const Text('Up'),
                    onPressed: () => _load(parent),
                  ),
                for (final MapEntry(key: shortcut, value: label)
                    in widget.suggestions.entries)
                  ActionChip(
                    avatar: const Icon(Icons.bookmark_rounded, size: 16),
                    label: Text(label),
                    onPressed: () => _load(shortcut),
                  ),
                if (Platform.isWindows)
                  for (final drive in _drives)
                    ActionChip(
                      avatar: const Icon(Icons.storage_rounded, size: 16),
                      label: Text(drive),
                      onPressed: () => _load(drive),
                    ),
                ActionChip(
                  avatar: const Icon(Icons.create_new_folder_rounded, size: 16),
                  label: const Text('New folder'),
                  onPressed: _createFolder,
                ),
              ],
            ),
            const SizedBox(height: CassetteSpace.sm),
            if (_error != null)
              Padding(
                padding: const EdgeInsets.only(bottom: CassetteSpace.sm),
                child: Text(
                  'Could not read this folder: $_error',
                  style: Theme.of(context).textTheme.bodySmall
                      ?.copyWith(color: c.danger),
                ),
              ),
            Expanded(
              child: _loading
                  ? const Center(child: CircularProgressIndicator())
                  : _directories.isEmpty
                  ? Center(
                      child: Text(
                        'No sub-folders here.\nPick this folder or go up.',
                        textAlign: TextAlign.center,
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    )
                  : ListView.builder(
                      itemCount: _directories.length,
                      itemBuilder: (context, index) {
                        final directory = _directories[index];
                        return ListTile(
                          dense: true,
                          contentPadding: EdgeInsets.zero,
                          leading: Icon(Icons.folder_rounded, color: c.accent),
                          title: Text(
                            p.basename(directory),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          onTap: () => _load(directory),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: _loading || _error != null ? null : _selectFolder,
          child: const Text('Use this folder'),
        ),
      ],
    );
  }
}
