import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:mediabrah/core/models/media_item.dart';
import 'package:mediabrah/core/storage/json_library_repository.dart';

void main() {
  late Directory tempDir;
  late File file;

  setUp(() {
    tempDir = Directory.systemTemp.createTempSync('mediabrah_lib_');
    file = File('${tempDir.path}/library.json');
  });

  tearDown(() {
    if (tempDir.existsSync()) tempDir.deleteSync(recursive: true);
  });

  test('round-trips media items', () async {
    final repo = JsonLibraryRepository(file: file);
    final item = MediaItem(
      id: '1',
      title: 'Tape',
      localPath: '/tmp/tape.mp4',
      kind: MediaKind.video,
      format: 'mp4',
      createdAt: DateTime(2026, 1, 1),
      isFavorite: true,
    );
    await repo.upsert(item);
    final loaded = await repo.loadAll();
    expect(loaded.length, 1);
    expect(loaded.first.title, 'Tape');
    expect(loaded.first.isFavorite, isTrue);
  });

  test('updates the private-vault flag and persists it', () async {
    final repo = JsonLibraryRepository(file: file);
    await repo.upsert(
      MediaItem(
        id: '4',
        title: 'Secret tape',
        localPath: '/tmp/secret.mp3',
        kind: MediaKind.audio,
        format: 'mp3',
        createdAt: DateTime(2026, 1, 4),
      ),
    );
    await repo.setPrivate('4', true);
    final hidden = await repo.findById('4');
    expect(hidden!.isPrivate, isTrue);

    // A fresh repository reads the flag back from disk.
    final reread = await JsonLibraryRepository(file: file).findById('4');
    expect(reread!.isPrivate, isTrue);

    await repo.setPrivate('4', false);
    expect((await repo.findById('4'))!.isPrivate, isFalse);
  });

  test('older library files default private tapes to visible', () async {
    await file.writeAsString(
      '[{"id":"old","title":"Old tape","localPath":"/tmp/old.mp4",'
      '"kind":"video","format":"mp4","createdAt":"2025-01-01T00:00:00.000"}]',
    );
    final loaded = await JsonLibraryRepository(file: file).findById('old');
    expect(loaded!.isPrivate, isFalse);
  });

  test('updates progress and favorite', () async {
    final repo = JsonLibraryRepository(file: file);
    final item = MediaItem(
      id: '2',
      title: 'Song',
      localPath: '/tmp/song.mp3',
      kind: MediaKind.audio,
      format: 'mp3',
      createdAt: DateTime(2026, 1, 2),
    );
    await repo.upsert(item);
    await repo.updateProgress('2', 42);
    await repo.setFavorite('2', true);
    await repo.markPlayed('2');
    final loaded = await repo.findById('2');
    expect(loaded!.positionSeconds, 42);
    expect(loaded.isFavorite, isTrue);
    expect(loaded.playCount, 1);
    expect(loaded.lastPlayedAt, isNotNull);
  });

  test('delete removes item', () async {
    final repo = JsonLibraryRepository(file: file);
    await repo.upsert(
      MediaItem(
        id: '3',
        title: 'X',
        localPath: '/tmp/x.mp4',
        kind: MediaKind.video,
        format: 'mp4',
        createdAt: DateTime(2026, 1, 3),
      ),
    );
    await repo.delete('3');
    expect(await repo.loadAll(), isEmpty);
  });
}
