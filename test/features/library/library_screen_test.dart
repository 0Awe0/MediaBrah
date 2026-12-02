import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mediabrah/core/models/media_item.dart';
import 'package:mediabrah/core/theme/cassette_theme.dart';
import 'package:mediabrah/core/storage/library_repository.dart';
import 'package:mediabrah/features/library/library_provider.dart';
import 'package:mediabrah/features/library/library_screen.dart';

class _FakeRepo implements LibraryRepository {
  List<MediaItem> items;

  _FakeRepo(this.items);

  @override
  Future<List<MediaItem>> loadAll() async => List<MediaItem>.of(items);

  @override
  List<MediaItem> loadAllSync() => List<MediaItem>.of(items);

  @override
  Future<void> saveAll(List<MediaItem> items) async {}

  @override
  Future<MediaItem?> findById(String id) async =>
      items.firstWhere((e) => e.id == id);

  @override
  Future<void> upsert(MediaItem item) async {}

  @override
  Future<void> delete(String id) async {}

  @override
  Future<void> setFavorite(String id, bool value) async {}

  @override
  Future<void> updateProgress(String id, int positionSeconds) async {}

  @override
  Future<void> markPlayed(String id) async {}
}

void main() {
  testWidgets('LibraryScreen renders saved video and music items', (
    tester,
  ) async {
    final repo = _FakeRepo([
      MediaItem(
        id: 'v1',
        title: 'Cool Video',
        localPath: r'C:\media\Cool Video.mp4',
        kind: MediaKind.video,
        format: 'mp4',
        createdAt: DateTime(2026),
        sourceUrl: 'https://youtu.be/v1',
        channel: 'Someone',
      ),
      MediaItem(
        id: 'a1',
        title: 'Cool Song',
        localPath: r'C:\media\Cool Song.mp3',
        kind: MediaKind.audio,
        format: 'mp3',
        createdAt: DateTime(2026),
        sourceUrl: 'https://youtu.be/a1',
        channel: 'Someone',
      ),
    ]);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [libraryRepositoryProvider.overrideWithValue(repo)],
        child: MaterialApp(
          theme: CassetteTheme.light(),
          home: const Scaffold(body: LibraryScreen()),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // Videos tab (default) renders saved video items.
    expect(find.text('Cool Video'), findsOneWidget);

    // Switch to the Music tab and confirm saved audio items render too.
    await tester.tap(find.text('MUSIC'));
    await tester.pumpAndSettle();
    expect(find.text('Cool Song'), findsOneWidget);
  });
}
