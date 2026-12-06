import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:mediabrah/core/engine/local_media_info.dart';
import 'package:mediabrah/core/models/audio_tags.dart';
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

  test(
    'refreshing MP3 tags preserves identity, favorite and play history',
    () async {
      final repo = JsonLibraryRepository(file: file);
      final playback = JsonLibraryRepository(file: file);
      final item = MediaItem(
        id: 'song',
        title: '01-filename',
        localPath: '/tmp/01-filename.mp3',
        sourceUrl: 'https://example.com/song',
        kind: MediaKind.audio,
        format: 'mp3',
        channel: 'Original channel',
        createdAt: DateTime(2026, 1, 2),
      );
      await repo.upsert(item);
      final tags = AudioTags.fromMap({
        'TITLE': 'Song Title',
        'ARTIST': 'Lead\u0000Guest',
        'Album Artist': 'Various Artists',
        'album': 'Compilation',
        'date': '2024-10-23',
        'genre': 'Soul',
        'track': '04/12',
        'disc': '2/3',
        'composer': 'Composer',
      });
      final info = LocalMediaInfo(
        audioTags: tags,
        thumbnailPath: '/tmp/cover.jpg',
        duration: 42,
      );
      await Future.wait([
        playback.markPlayed(item.id),
        repo.update(item.id, info.applyTo),
        playback.setFavorite(item.id, true),
      ]);

      final actual = (await repo.findById(item.id))!;
      expect(actual.title, 'Song Title');
      expect(actual.artistLabel, 'Lead; Guest');
      expect(actual.channel, 'Original channel');
      expect(actual.sourceUrl, item.sourceUrl);
      expect(actual.localPath, item.localPath);
      expect(actual.audioTags?.year, 2024);
      expect(actual.audioTags?.track, '04/12');
      expect(actual.audioTags, tags);
      expect(actual.thumbnailPath, info.thumbnailPath);
      expect(actual.durationSeconds, 42);
      expect(actual.isFavorite, isTrue);
      expect(actual.playCount, 1);
      expect(await repo.update(item.id, info.applyTo), isFalse);

      await repo.update(item.id, const LocalMediaInfo().applyTo);
      final untagged = (await repo.findById(item.id))!;
      expect(untagged.title, '01-filename');
      expect(untagged.audioTags, isNull);
      expect(untagged.isFavorite, isTrue);
    },
  );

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
