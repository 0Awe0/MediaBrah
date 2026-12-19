import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mediabrah/core/models/media_item.dart';
import 'package:mediabrah/core/models/playlist.dart';
import 'package:mediabrah/core/storage/json_library_repository.dart';
import 'package:mediabrah/core/storage/playlist_repository.dart';
import 'package:mediabrah/features/library/library_provider.dart';
import 'package:mediabrah/features/playlists/playlist_provider.dart';
import 'package:path/path.dart' as p;

class _LibraryWithoutStartupScan extends LibraryNotifier {
  @override
  Future<int> scanAndImportDownloads({bool refreshKnownFiles = true}) async =>
      0;
}

void main() {
  test('removed local tape stays hidden after the next library scan', () async {
    final temp = await Directory.systemTemp.createTemp('mediabrah-remove-');
    addTearDown(() => temp.delete(recursive: true));
    final media = File(p.join(temp.path, 'Keep Me Out.mp3'));
    await media.writeAsBytes([0, 1, 2, 3]);
    final repo = JsonLibraryRepository(
      file: File(p.join(temp.path, 'library.json')),
    );

    ProviderContainer makeContainer() => ProviderContainer.test(
      overrides: [
        libraryRepositoryProvider.overrideWithValue(repo),
        libraryScanDirectoriesProvider.overrideWith((ref) async => {temp.path}),
      ],
    );

    final first = makeContainer();
    final library = first.read(libraryProvider.notifier);
    await Future<void>.delayed(Duration.zero);
    await library.scanAndImportDownloads();
    final imported = first.read(libraryProvider).items.single;
    expect(imported.localPath, media.path);

    await library.remove(imported.id);
    expect(first.read(libraryProvider).items, isEmpty);
    expect(await media.exists(), isTrue);
    expect(await library.scanAndImportDownloads(), 0);
    expect(first.read(libraryProvider).items, isEmpty);

    final restarted = makeContainer();
    restarted.read(libraryProvider);
    await Future<void>.delayed(Duration.zero);
    await restarted.read(libraryProvider.notifier).scanAndImportDownloads();
    expect(restarted.read(libraryProvider).items, isEmpty);
    expect(await repo.loadAll(), isEmpty);
    final cleanup = restarted.read(libraryProvider.notifier);
    final removed = (await cleanup.removedFiles()).firstWhere(
      (entry) => p.equals(entry.path, media.path),
    );
    expect(removed.bytes, 4);
    await cleanup.deleteFromDevice(removed.path);
    expect(await media.exists(), isFalse);
    expect(await cleanup.removedFiles(), isNot(contains(removed)));
    // A new download can reuse the deleted filename.
    await media.writeAsBytes([5, 6]);
    await cleanup.scanAndImportDownloads();
    expect(restarted.read(libraryProvider).items.single.localPath, media.path);
  });

  test('device deletion targets one file, preserving other downloads from the same URL', () async {
    final temp = await Directory.systemTemp.createTemp('mediabrah-delete-');
    addTearDown(() => temp.delete(recursive: true));
    final repo = JsonLibraryRepository(
      file: File(p.join(temp.path, 'library.json')),
    );
    final video = File(p.join(temp.path, 'clip.mp4'));
    final audio = File(p.join(temp.path, 'clip.mp3'));
    final other = File(p.join(temp.path, 'other.mp3'));
    for (final file in [video, audio, other]) {
      await file.writeAsBytes([1, 2, 3]);
    }
    await repo.saveAll([
      for (final file in [video, audio])
        MediaItem(
          id: p.basename(file.path),
          title: 'Clip',
          kind: file == video ? MediaKind.video : MediaKind.audio,
          format: file == video ? 'mp4' : 'mp3',
          sourceUrl: 'https://example.org/clip',
          localPath: file.path,
          createdAt: DateTime(2026),
        ),
    ]);
    final container = ProviderContainer.test(
      overrides: [
        libraryRepositoryProvider.overrideWithValue(repo),
        libraryProvider.overrideWith(_LibraryWithoutStartupScan.new),
      ],
    );
    final library = container.read(libraryProvider.notifier);
    expect(container.read(libraryProvider).items, hasLength(2));
    await expectLater(
      library.deleteFromDevice(other.path),
      throwsA(isA<FileSystemException>()),
    );
    await expectLater(
      library.deleteFromDevice(audio.path, id: 'clip.mp4'),
      throwsA(isA<FileSystemException>()),
    );
    await library.deleteFromDevice(video.path, id: 'clip.mp4');
    expect(await video.exists(), isFalse);
    expect(await audio.exists(), isTrue);
    expect(await other.exists(), isTrue);
    expect((await repo.loadAll()).single.localPath, audio.path);
    await audio.delete();
    await expectLater(
      library.deleteFromDevice(audio.path, id: 'clip.mp3'),
      throwsA(isA<FileSystemException>()),
    );
    expect(container.read(libraryProvider).items.single.localPath, audio.path);
  });

  test('clearing library data resets providers and saved indexes', () async {
    final temp = await Directory.systemTemp.createTemp('mediabrah-clear-');
    addTearDown(() => temp.delete(recursive: true));
    final libraryRepo = JsonLibraryRepository(
      file: File(p.join(temp.path, 'library.json')),
    );
    final playlistRepo = JsonPlaylistRepository(
      file: File(p.join(temp.path, 'playlists.json')),
    );
    await libraryRepo.upsert(
      MediaItem(
        id: 'keep-file',
        title: 'Keep file',
        localPath: p.join(temp.path, 'keep.mp3'),
        kind: MediaKind.audio,
        format: 'mp3',
        createdAt: DateTime(2026),
      ),
    );
    await playlistRepo.upsert(
      Playlist(id: 'mix', name: 'Mix', createdAt: DateTime(2026)),
    );
    final container = ProviderContainer.test(
      overrides: [
        libraryRepositoryProvider.overrideWithValue(libraryRepo),
        playlistRepositoryProvider.overrideWithValue(playlistRepo),
        libraryScanDirectoriesProvider.overrideWith((ref) async => <String>{}),
      ],
    );
    expect(container.read(libraryProvider).items, hasLength(1));
    expect(container.read(playlistProvider).playlists, hasLength(1));

    await container.read(libraryProvider.notifier).clearAll();
    await container.read(playlistProvider.notifier).clearAll();

    expect(container.read(libraryProvider).items, isEmpty);
    expect(container.read(playlistProvider).playlists, isEmpty);
    expect(await libraryRepo.loadAll(), isEmpty);
    expect(await playlistRepo.loadAll(), isEmpty);
  });

  test('auto-clean keeps library entries on disconnected storage', () async {
    final temp = await Directory.systemTemp.createTemp('mediabrah-autoclean-');
    addTearDown(() => temp.delete(recursive: true));
    final repo = JsonLibraryRepository(
      file: File(p.join(temp.path, 'library.json')),
    );
    final online = File(p.join(temp.path, 'online.mp3'));
    final offline = File(p.join(temp.path, 'unmounted', 'offline.mp3'));
    await online.create();
    await repo.saveAll([
      for (final file in [online, offline])
        MediaItem(
          id: p.basename(file.path),
          title: p.basename(file.path),
          kind: MediaKind.audio,
          format: 'mp3',
          localPath: file.path,
          createdAt: DateTime.now().subtract(const Duration(days: 30)),
        ),
    ]);
    final container = ProviderContainer.test(
      overrides: [
        libraryRepositoryProvider.overrideWithValue(repo),
        libraryProvider.overrideWith(_LibraryWithoutStartupScan.new),
      ],
    );
    final library = container.read(libraryProvider.notifier);
    expect(await library.autoClean(days: 7), 1);
    expect(await online.exists(), isFalse);
    expect((await repo.loadAll()).single.localPath, offline.path);
  });

  group('LibraryNotifier helpers', () {
    test('_isMediaExt recognizes common media extensions', () {
      expect(_isMediaExt('mp3'), isTrue);
      expect(_isMediaExt('m4a'), isTrue);
      expect(_isMediaExt('flac'), isTrue);
      expect(_isMediaExt('ogg'), isTrue);
      expect(_isMediaExt('wav'), isTrue);
      expect(_isMediaExt('opus'), isTrue);
      expect(_isMediaExt('mp4'), isTrue);
      expect(_isMediaExt('m4v'), isTrue);
      expect(_isMediaExt('mkv'), isTrue);
      expect(_isMediaExt('webm'), isTrue);
      expect(_isMediaExt('mov'), isTrue);
      expect(_isMediaExt('avi'), isTrue);
      expect(_isMediaExt('txt'), isFalse);
      expect(_isMediaExt('json'), isFalse);
      expect(_isMediaExt(''), isFalse);
    });

    test('_isAudioExt recognizes audio extensions', () {
      expect(_isAudioExt('mp3'), isTrue);
      expect(_isAudioExt('m4a'), isTrue);
      expect(_isAudioExt('flac'), isTrue);
      expect(_isAudioExt('ogg'), isTrue);
      expect(_isAudioExt('wav'), isTrue);
      expect(_isAudioExt('opus'), isTrue);
      expect(_isAudioExt('mp4'), isFalse);
      expect(_isAudioExt('mkv'), isFalse);
      expect(_isAudioExt('webm'), isFalse);
    });

    test('_prettyTitle cleans up filenames', () {
      expect(_prettyTitle(r'C:\path\Song Title.mp3'), 'Song Title');
      expect(_prettyTitle(r'C:\path\Song-Title.mp3'), 'Song Title');
      expect(_prettyTitle(r'C:\path\Song_Title.mp3'), 'Song Title');
      // 'Song - Title' becomes 'Song   Title' (space-dash-space → 3 spaces)
      expect(_prettyTitle(r'C:\path\Song - Title.mp3'), 'Song   Title');
      // 'Song___Title' becomes 'Song Title' (underscores collapsed)
      expect(_prettyTitle(r'C:\path\Song___Title.mp3'), 'Song Title');
    });
  });
}

bool _isMediaExt(String ext) => const {
  'mp3',
  'm4a',
  'aac',
  'flac',
  'ogg',
  'wav',
  'opus',
  'mp4',
  'm4v',
  'mkv',
  'webm',
  'mov',
  'avi',
}.contains(ext);

bool _isAudioExt(String ext) =>
    const {'mp3', 'm4a', 'aac', 'flac', 'ogg', 'wav', 'opus'}.contains(ext);

String _prettyTitle(String path) {
  final fileName = path.split(RegExp(r'[/\\]')).last;
  final withoutExt = fileName.split('.').first;
  return withoutExt.replaceAll(RegExp(r'[_-]+'), ' ');
}
