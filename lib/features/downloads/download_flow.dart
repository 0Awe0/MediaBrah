import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/engine/download_engine.dart';
import 'download_presets.dart';
import 'download_service.dart';
import 'download_sheet.dart';

/// Inspects pasted text and opens the download sheet. Returns true when the
/// user queued something.
Future<bool> inspectAndDownload(
  BuildContext context,
  WidgetRef ref,
  String input, {
  DownloadPreset? initialPreset,
}) async {
  final messenger = ScaffoldMessenger.of(context);
  try {
    final inspected = await ref.read(downloadServiceProvider).inspect(input);
    if (!context.mounted) return false;

    final queued = await showDownloadSheet(
      context,
      inspected,
      initialPreset: initialPreset,
    );
    if (queued != true || !context.mounted) return false;

    messenger.showSnackBar(
      SnackBar(
        content: const Text('Tape queued — the reels are spinning.'),
        action: SnackBarAction(
          label: 'View',
          onPressed: () => context.go('/downloads'),
        ),
      ),
    );
    return true;
  } on FormatException catch (error) {
    messenger.showSnackBar(SnackBar(content: Text(error.message)));
  } on EngineException catch (error) {
    messenger.showSnackBar(
      SnackBar(
        content: Text(error.message),
        action: error.details == null
            ? null
            : SnackBarAction(
                label: 'Details',
                onPressed: () => _showDetails(context, error),
              ),
      ),
    );
  } catch (_) {
    messenger.showSnackBar(
      const SnackBar(
        content: Text('Could not inspect that link right now.'),
      ),
    );
  }
  return false;
}

void _showDetails(BuildContext context, EngineException error) {
  showDialog<void>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      title: const Text('Engine said'),
      content: SingleChildScrollView(
        child: Text(error.details ?? error.message),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(dialogContext).pop(),
          child: const Text('Got it'),
        ),
      ],
    ),
  );
}
