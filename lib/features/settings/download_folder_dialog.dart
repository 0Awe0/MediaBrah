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

Future<List<String>> _folderSuggestions() async {
  final paths = <String>[];
  final defaultDir = DownloadPaths.defaultDirectory;
  if (defaultDir != null) paths.add(defaultDir);

  if (Platform.isWindows) {
    final home =
        Platform.environment['USERPROFILE'] ?? Platform.environment['HOME'];
    if (home != null && home.isNotEmpty) {
      paths.add(p.join(home, 'Videos', DownloadPaths.appFolderName));
      paths.add(p.join(home, 'Documents', DownloadPaths.appFolderName));
    }
  }

  if (Platform.isAndroid) {
    try {
      final dirs = await getExternalStorageDirectories(
        type: StorageDirectory.music,
      );
      if (dirs != null) {
        paths.addAll(dirs.map((dir) => dir.path));
      }
    } catch (_) {
      // External storage may be unavailable; the text field still works.
    }
    // Also add the app's private directory as a fallback
    try {
      final appDir = await getApplicationDocumentsDirectory();
      paths.add(p.join(appDir.path, DownloadPaths.appFolderName));
    } catch (_) {}
  }

  return paths.toSet().toList(growable: false);
}

class _FolderDialog extends StatefulWidget {
  const _FolderDialog({required this.current, required this.suggestions});

  final String? current;
  final List<String> suggestions;

  @override
  State<_FolderDialog> createState() => _FolderDialogState();
}

class _FolderDialogState extends State<_FolderDialog> {
  late final TextEditingController _controller = TextEditingController(
    text: widget.current ?? '',
  );

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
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
                for (final path in widget.suggestions)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    dense: true,
                    leading: Icon(
                      Icons.folder_rounded,
                      color: path == current ? c.accent : c.inkMuted,
                    ),
                    title: Text(
                      p.basename(path).isEmpty ? path : p.basename(path),
                    ),
                    subtitle: Text(
                      path,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    trailing: path == current
                        ? Icon(Icons.check_rounded, color: c.accent)
                        : null,
                    onTap: () => Navigator.of(context).pop(path),
                  ),
                const SizedBox(height: CassetteSpace.sm),
                const Divider(height: 1),
                const SizedBox(height: CassetteSpace.sm),
              ],
              TextField(
                controller: _controller,
                decoration: const InputDecoration(
                  labelText: 'Custom folder',
                  hintText: r'C:\Users\you\Media\MediaBrah',
                ),
                onSubmitted: (value) => Navigator.of(context).pop(value),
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
          onPressed: () => Navigator.of(context).pop(''),
          child: const Text('Use default'),
        ),
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () => Navigator.of(context).pop(_controller.text.trim()),
          child: const Text('Use this folder'),
        ),
      ],
    );
  }
}
