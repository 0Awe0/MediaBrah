import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'package:uuid/uuid.dart';

import '../../core/engine/media_converter.dart';
import '../../core/engine/local_media_info.dart';
import '../../core/models/media_item.dart';
import '../../core/theme/cassette_theme.dart';
import '../../core/theme/cassette_tokens.dart';
import '../../core/theme/cassette_typography.dart';
import '../library/library_provider.dart';

Future<void> showConvertDialog(BuildContext context) {
  return showDialog<void>(
    context: context,
    builder: (_) => const _ConvertDialog(),
  );
}

class _ConvertDialog extends ConsumerStatefulWidget {
  const _ConvertDialog();

  @override
  ConsumerState<_ConvertDialog> createState() => _ConvertDialogState();
}

class _ConvertDialogState extends ConsumerState<_ConvertDialog> {
  final TextEditingController _pathController = TextEditingController();
  ConversionFormat _format = ConversionFormat.mp3;
  bool _busy = false;

  @override
  void dispose() {
    _pathController.dispose();
    super.dispose();
  }

  Future<void> _pickFromLibrary() async {
    final items = ref.read(libraryProvider).revealed;
    if (items.isEmpty) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Your library is empty.')));
      return;
    }

    final selected = await showDialog<MediaItem>(
      context: context,
      builder: (dialogContext) => SimpleDialog(
        title: const Text('Pick a tape'),
        children: [
          for (final item in items)
            SimpleDialogOption(
              onPressed: () => Navigator.of(dialogContext).pop(item),
              child: Text(
                item.title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
        ],
      ),
    );
    if (selected != null && mounted) {
      setState(() => _pathController.text = selected.localPath);
    }
  }

  Future<void> _convert() async {
    final inputPath = _pathController.text.trim();
    if (inputPath.isEmpty) {
      _snack('Choose a file first.');
      return;
    }
    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);
    setState(() => _busy = true);

    try {
      final converter = const MediaConverter();
      final output = await converter.convert(
        inputPath: inputPath,
        format: _format,
      );

      final item = MediaItem(
        id: const Uuid().v4(),
        title: p.basenameWithoutExtension(output.path),
        localPath: output.path,
        kind: _format.isAudio ? MediaKind.audio : MediaKind.video,
        format: _format.extension,
        createdAt: DateTime.now(),
        sizeBytes: output.existsSync() ? output.lengthSync() : null,
      );
      final info = item.isMp3 ? await extractLocalMediaInfo(output.path) : null;
      if (!mounted) return;
      await ref.read(libraryProvider.notifier).add(info?.applyTo(item) ?? item);

      if (!mounted) return;
      navigator.pop();
      messenger.showSnackBar(
        SnackBar(
          content: Text('Converted to ${_format.label} and added to library.'),
        ),
      );
    } on ConversionException catch (error) {
      if (!mounted) return;
      setState(() => _busy = false);
      _snack(error.message);
    } catch (_) {
      if (!mounted) return;
      setState(() => _busy = false);
      _snack('Conversion failed.');
    }
  }

  void _snack(String message) {
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    final c = context.cassette;
    final input = _pathController.text.trim();
    final outputPreview = input.isEmpty
        ? null
        : MediaConverter.outputFor(input, _format);

    return AlertDialog(
      title: const Text('Convert a file'),
      content: SizedBox(
        width: 480,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              TextField(
                controller: _pathController,
                enabled: !_busy,
                style: CassetteTypography.monoStyle(size: 11),
                decoration: InputDecoration(
                  labelText: 'Source file',
                  hintText: r'C:\Users\you\Videos\clip.mkv',
                  suffixIcon: IconButton(
                    tooltip: 'Pick from library',
                    icon: const Icon(Icons.library_music_outlined),
                    onPressed: _busy ? null : _pickFromLibrary,
                  ),
                ),
                onChanged: (_) => setState(() {}),
              ),
              const SizedBox(height: CassetteSpace.md),
              DropdownButtonFormField<ConversionFormat>(
                initialValue: _format,
                decoration: const InputDecoration(labelText: 'Convert to'),
                items: [
                  for (final format in MediaConverter.supportedFormats)
                    DropdownMenuItem(value: format, child: Text(format.label)),
                ],
                onChanged: _busy
                    ? null
                    : (value) {
                        if (value == null) return;
                        setState(() => _format = value);
                      },
              ),
              if (outputPreview != null) ...[
                const SizedBox(height: CassetteSpace.sm),
                Text(
                  'Output: $outputPreview',
                  style: CassetteTypography.monoStyle(
                    size: 10,
                    color: c.inkMuted,
                  ),
                ),
              ],
              const SizedBox(height: CassetteSpace.sm),
              Text(
                'FFmpeg runs locally; the original file is left untouched.',
                style: CassetteTypography.monoStyle(
                  size: 10,
                  color: c.inkMuted,
                ),
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _busy ? null : () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: _busy ? null : _convert,
          child: _busy
              ? const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Text('Convert'),
        ),
      ],
    );
  }
}
