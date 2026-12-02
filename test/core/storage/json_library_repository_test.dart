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
