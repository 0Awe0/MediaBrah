import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mediabrah/core/models/playlist.dart';
import 'package:mediabrah/core/storage/playlist_repository.dart';
import 'package:mediabrah/features/playlists/playlist_provider.dart';

void main() {
  late Directory temp;

  setUp(() async {
    temp = await Directory.systemTemp.createTemp('mediabrah-playlists-');
  });

  tearDown(() async {
    if (await temp.exists()) await temp.delete(recursive: true);
  });

  test('concurrent playlist edits keep every change', () async {
    final repo = JsonPlaylistRepository(
      file: File('${temp.path}/playlists.json'),
    );
    await Future.wait([
      for (var i = 0; i < 8; i++)
        repo.upsert(
          Playlist(id: 'mix-$i', name: 'Mix $i', createdAt: DateTime(2026)),
        ),
    ]);

    final loaded = await repo.loadAll();
    expect(loaded, hasLength(8));
    expect(
      loaded.map((playlist) => playlist.id).toSet(),
      {for (var i = 0; i < 8; i++) 'mix-$i'},
    );
  });

  test('a corrupt playlist file is not overwritten as empty', () async {
    final file = File('${temp.path}/playlists.json');
    await file.writeAsString('{not valid json');
    final repo = JsonPlaylistRepository(file: file);

    await expectLater(
      repo.upsert(Playlist(id: 'new', name: 'New', createdAt: DateTime(2026))),
      throwsA(anything),
    );
    expect(await file.readAsString(), '{not valid json');
  });

  test('reordering visible entries leaves unresolved slots in place', () async {
    final file = File('${temp.path}/playlists.json');
    final repo = JsonPlaylistRepository(file: file);
    await repo.upsert(
      Playlist(
        id: 'mix',
        name: 'Mix',
        itemIds: const ['a', 'missing', 'b'],
        createdAt: DateTime(2026),
      ),
    );
    final container = ProviderContainer.test(
      overrides: [playlistRepositoryProvider.overrideWithValue(repo)],
    );
    final notifier = container.read(playlistProvider.notifier);

    await notifier.reorder(
      'mix',
      1,
      0,
      visibleIds: const ['a', 'b'],
    );

    expect(
      await repo.loadAll().then((items) => items.single.itemIds),
      ['b', 'missing', 'a'],
    );
  });
}
