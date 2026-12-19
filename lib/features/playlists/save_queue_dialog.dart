import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'playlist_provider.dart';

class SaveQueueDialog extends ConsumerStatefulWidget {
  const SaveQueueDialog({super.key, required this.ids});

  final List<String> ids;

  @override
  ConsumerState<SaveQueueDialog> createState() => _SaveQueueDialogState();
}

class _SaveQueueDialogState extends ConsumerState<SaveQueueDialog> {
  final _name = TextEditingController();
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    _name.text =
        'Mix · ${now.toIso8601String().substring(0, 16).replaceFirst('T', ' ')}';
  }

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_saving) return;
    final name = _name.text.trim();
    if (name.isEmpty) {
      setState(() => _error = 'Enter a playlist name.');
      return;
    }
    setState(() => _saving = true);
    try {
      await ref
          .read(playlistProvider.notifier)
          .create(name, itemIds: widget.ids);
      if (mounted) Navigator.pop(context, name);
    } catch (_) {
      if (mounted) {
        setState(() {
          _saving = false;
          _error = 'Could not save this playlist. Try again.';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Save playlist'),
    content: TextField(
      controller: _name,
      enabled: !_saving,
      onSubmitted: (_) => _save(),
      decoration: InputDecoration(
        labelText: 'Playlist name',
        helperText: '${widget.ids.length} tracks in queue order',
        errorText: _error,
      ),
    ),
    actions: [
      TextButton(
        onPressed: _saving ? null : () => Navigator.pop(context),
        child: const Text('Cancel'),
      ),
      FilledButton(
        onPressed: _saving ? null : _save,
        child: const Text('Save'),
      ),
    ],
  );
}
