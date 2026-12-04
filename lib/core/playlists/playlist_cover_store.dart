import 'dart:io';
import 'dart:ui' as ui;

import 'package:file_selector/file_selector.dart';
import 'package:path/path.dart' as p;
import 'package:uuid/uuid.dart';

import '../storage/storage_paths.dart';

/// Owns normalized cover copies, never the user's original image.
class PlaylistCoverStore {
  PlaylistCoverStore({Directory? directory})
    : directory =
          directory ??
          Directory(
            p.join(StoragePaths.appDataDirSync().path, 'playlist-covers'),
          );

  final Directory directory;

  Future<String> importImage(XFile source) async {
    if (await source.length() > 20 * 1024 * 1024) {
      throw const FormatException('Choose an image smaller than 20 MB.');
    }
    final codec = await ui.instantiateImageCodec(
      await source.readAsBytes(),
      targetWidth: 512,
      allowUpscaling: false,
    );
    try {
      final frame = await codec.getNextFrame();
      try {
        final data = await frame.image.toByteData(
          format: ui.ImageByteFormat.png,
        );
        if (data == null) {
          throw const FormatException('Cannot read this image.');
        }
        await directory.create(recursive: true);
        final file = File(p.join(directory.path, '${const Uuid().v4()}.png'));
        await file.writeAsBytes(data.buffer.asUint8List(), flush: true);
        return file.path;
      } finally {
        frame.image.dispose();
      }
    } finally {
      codec.dispose();
    }
  }

  Future<void> removeOwned(String? path) async {
    if (path == null || !p.equals(p.dirname(path), directory.path)) return;
    try {
      final file = File(path);
      if (await file.exists()) await file.delete();
    } on FileSystemException {
      // A stale copy can be cleaned later; it must not block a saved edit.
    }
  }
}
