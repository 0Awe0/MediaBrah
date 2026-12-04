import 'dart:io';
import 'dart:ui' as ui;

import 'package:file_selector/file_selector.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mediabrah/core/playlists/playlist_cover_store.dart';
import 'package:mediabrah/core/storage/playlist_repository.dart';
import 'package:mediabrah/features/playlists/playlist_provider.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
    'cover survives restart; replacing and resetting only remove owned copies',
    () async {
      final dir = Directory.systemTemp.createTempSync('mediabrah-covers-');
      addTearDown(() => dir.deleteSync(recursive: true));
      final recorder = ui.PictureRecorder();
      ui.Canvas(recorder)
          .drawPaint(ui.Paint()..color = const ui.Color(0xff112233));
      final picture = recorder.endRecording();
      final image = await picture.toImage(4, 2);
      final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
      image.dispose();
      picture.dispose();
      final original = File('${dir.path}/original.png');
      await original.writeAsBytes(bytes!.buffer.asUint8List());
      final store = PlaylistCoverStore(
        directory: Directory('${dir.path}/covers'),
      );
      final repo = JsonPlaylistRepository(
        file: File('${dir.path}/playlists.json'),
      );
      ProviderContainer container() => ProviderContainer.test(
        overrides: [
          playlistRepositoryProvider.overrideWithValue(repo),
          playlistCoverStoreProvider.overrideWithValue(store),
        ],
      );

      final first = container();
      final notifier = first.read(playlistProvider.notifier);
      final playlist = await notifier.create('Mixtape');
      await notifier.setCover(playlist.id, XFile(original.path));
      final path = first.read(playlistProvider).playlists.single.coverPath!;
      expect(path, isNot(original.path));
      expect(File(path).existsSync(), isTrue);

      final second = container();
      expect(second.read(playlistProvider).playlists.single.coverPath, path);
      final edits = second.read(playlistProvider.notifier);
      await edits.setCover(playlist.id, XFile(original.path));
      final replacement = second
          .read(playlistProvider)
          .playlists
          .single
          .coverPath!;
      expect(replacement, isNot(path));
      expect(File(path).existsSync(), isFalse);
      expect(original.existsSync(), isTrue);
      await edits.setCover(playlist.id, null);
      expect(repo.loadAllSync().single.coverPath, isNull);
      expect(File(replacement).existsSync(), isFalse);
      expect(original.existsSync(), isTrue);
      await store.removeOwned(original.path);
      expect(original.existsSync(), isTrue);

      await edits.setCover(playlist.id, XFile(original.path));
      final deleted = second.read(playlistProvider).playlists.single.coverPath!;
      await edits.delete(playlist.id);
      expect(File(deleted).existsSync(), isFalse);
      expect(original.existsSync(), isTrue);
    },
  );

  test('invalid images are rejected without creating managed copies', () async {
    final dir = Directory.systemTemp.createTempSync('mediabrah-invalid-cover-');
    addTearDown(() => dir.deleteSync(recursive: true));
    final store = PlaylistCoverStore(
      directory: Directory('${dir.path}/covers'),
    );
    final invalid = File('${dir.path}/bad.png')
      ..writeAsStringSync('not an image');
    await expectLater(
      store.importImage(XFile(invalid.path)),
      throwsA(anything),
    );
    expect(store.directory.existsSync(), isFalse);
    expect(invalid.existsSync(), isTrue);
  });
}
