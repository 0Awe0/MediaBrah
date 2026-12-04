import 'package:file_selector/file_selector.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'playlist_provider.dart';

Future<void> choosePlaylistCover(
  BuildContext context,
  WidgetRef ref,
  String id, {
  bool reset = false,
}) async {
  final messenger = ScaffoldMessenger.of(context);
  try {
    final image = reset
        ? null
        : await openFile(
            acceptedTypeGroups: const [
              XTypeGroup(
                label: 'Cover images',
                extensions: ['png', 'jpg', 'jpeg', 'webp'],
                mimeTypes: ['image/png', 'image/jpeg', 'image/webp'],
              ),
            ],
          );
    if (!context.mounted || (!reset && image == null)) return;
    await ref.read(playlistProvider.notifier).setCover(id, image);
  } catch (_) {
    if (context.mounted) {
      messenger.showSnackBar(
        const SnackBar(
          content: Text(
            'Could not save that cover. Choose a PNG, JPEG or WebP under 20 MB.',
          ),
        ),
      );
    }
  }
}
