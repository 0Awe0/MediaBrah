import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;

import '../../core/theme/cassette_theme.dart';
import '../../core/util/formatters.dart';
import '../downloads/download_queue.dart';
import '../downloads/download_task.dart';
import 'library_provider.dart';

Future<bool> confirmMediaDeletion(
  BuildContext context,
  WidgetRef ref,
  String path, {
  String? id,
}) async {
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (dialog) => AlertDialog(
      title: const Text('Delete from device?'),
      scrollable: true,
      content: Text(
        'Permanently delete this file? This cannot be undone.\n\n$path',
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(dialog, false),
          child: const Text('Cancel'),
        ),
        FilledButton(
          style: FilledButton.styleFrom(
            backgroundColor: dialog.cassette.danger,
          ),
          onPressed: () => Navigator.pop(dialog, true),
          child: const Text('Delete file'),
        ),
      ],
    ),
  );
  if (confirmed != true || !context.mounted) return false;
  final messenger = ScaffoldMessenger.of(context);
  final library = ref.read(libraryProvider.notifier);
  final queue = ref.read(downloadQueueProvider.notifier);
  final completed = [
    for (final task in ref.read(downloadQueueProvider).tasks)
      if (task.status == DownloadStatus.completed &&
          task.filePath != null &&
          p.equals(task.filePath!, path))
        task.id,
  ];
  try {
    await library.deleteFromDevice(path, id: id);
    for (final taskId in completed) {
      await queue.remove(taskId);
    }
  } catch (_) {
    if (messenger.mounted) {
      messenger.showSnackBar(
        const SnackBar(
          content: Text(
            'Could not finish deleting. Check file access and storage, then retry.',
          ),
        ),
      );
    }
    return false;
  }
  if (messenger.mounted) {
    messenger.showSnackBar(
      const SnackBar(content: Text('File deleted from device.')),
    );
  }
  return true;
}

class RemovedFilesScreen extends ConsumerStatefulWidget {
  const RemovedFilesScreen({super.key});

  @override
  ConsumerState<RemovedFilesScreen> createState() => _RemovedFilesScreenState();
}

class _RemovedFilesScreenState extends ConsumerState<RemovedFilesScreen> {
  late var _files = ref.read(libraryProvider.notifier).removedFiles();

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Removed files')),
    body: SafeArea(
      child: FutureBuilder(
        future: _files,
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return const Center(child: Text('Could not check storage.'));
          }
          final files = snapshot.data;
          if (files == null) {
            return const Center(child: CircularProgressIndicator());
          }
          if (files.isEmpty) {
            return const Center(
              child: Text('No removed files found on connected storage.'),
            );
          }
          return ListView.builder(
            itemCount: files.length,
            itemBuilder: (context, index) {
              final file = files[index];
              return ListTile(
                title: Text(p.basename(file.path)),
                subtitle: Text(
                  '${formatBytes(file.bytes)} · ${p.dirname(file.path)}',
                ),
                trailing: IconButton(
                  icon: Icon(
                    Icons.delete_outline_rounded,
                    color: context.cassette.danger,
                  ),
                  tooltip: 'Delete from device',
                  onPressed: () async {
                    final deleted = await confirmMediaDeletion(
                      context,
                      ref,
                      file.path,
                    );
                    if (mounted && deleted) {
                      setState(
                        () => _files = ref
                            .read(libraryProvider.notifier)
                            .removedFiles(),
                      );
                    }
                  },
                ),
              );
            },
          );
        },
      ),
    ),
  );
}
