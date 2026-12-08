import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mediabrah/core/models/audio_tags.dart';
import 'package:mediabrah/core/models/media_item.dart';
import 'package:mediabrah/core/models/playlist.dart';
import 'package:mediabrah/features/library/library_provider.dart';
import 'package:mediabrah/features/playlists/playlist_detail_screen.dart';
import 'package:mediabrah/features/playlists/playlist_provider.dart';

final _playlist = Playlist(
  id: 'mix',
  name: 'Road trip',
  itemIds: const ['existing'],
  createdAt: DateTime(2026),
);

class _Library extends LibraryNotifier {
  @override
  LibraryState build() => LibraryState(
    vaultUnlocked: true,
    items: [
      for (final (id, title, artist, album) in [
        ('existing', 'Already Added', 'House Band', null),
        ('one', 'Night Drive', 'Mira', 'City Lights'),
        ('two', 'First Light', 'Tala', 'Sunrise Sessions'),
        ('private', 'Secret Song', 'Mira', null),
      ])
        MediaItem(
          id: id,
          title: title,
          localPath: '$id.mp3',
          kind: MediaKind.audio,
          format: 'mp3',
          createdAt: DateTime(2026),
          audioTags: AudioTags(artist: artist, album: album),
          isPrivate: id == 'private',
        ),
    ],
  );
}

class _Playlists extends PlaylistNotifier {
  @override
  PlaylistState build() => PlaylistState(playlists: [_playlist]);

  @override
  Future<void> addItems(String playlistId, List<String> itemIds) async {
    state = PlaylistState(
      playlists: [
        _playlist.copyWith(itemIds: [..._playlist.itemIds, ...itemIds]),
      ],
    );
  }
}

void main() {
  testWidgets('playlist search keeps selections and follows vault visibility', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360, 720);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final library = _Library();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          libraryProvider.overrideWith(() => library),
          playlistProvider.overrideWith(_Playlists.new),
        ],
        child: MaterialApp(home: PlaylistDetailScreen(playlist: _playlist)),
      ),
    );
    await tester.tap(find.byTooltip('Add tapes'));
    await tester.pumpAndSettle();
    final dialog = find.byType(AlertDialog);
    final search = find.byType(TextField);
    Finder inDialog(String text) =>
        find.descendant(of: dialog, matching: find.text(text));

    expect(inDialog('Already Added'), findsNothing);
    tester.view.viewInsets = const FakeViewPadding(bottom: 280);
    await tester.enterText(search, '  MIRA ');
    await tester.pumpAndSettle();
    await tester.tap(inDialog('Night Drive'));
    await tester.pumpAndSettle();
    await tester.tap(inDialog('Secret Song'));
    await tester.pumpAndSettle();
    expect(inDialog('Add 2'), findsOneWidget);

    library.lockVault();
    await tester.pumpAndSettle();
    expect(inDialog('Secret Song'), findsNothing);
    expect(inDialog('Add 1'), findsOneWidget);
    await tester.enterText(search, 'sunrise sessions');
    await tester.pumpAndSettle();
    await tester.tap(inDialog('First Light'));
    await tester.pumpAndSettle();
    await tester.enterText(search, 'night drive');
    await tester.pumpAndSettle();
    expect(
      tester.widget<CheckboxListTile>(find.byType(CheckboxListTile)).value,
      isTrue,
    );
    expect(inDialog('Add 2'), findsOneWidget);

    await tester.enterText(search, 'no such song');
    await tester.pumpAndSettle();
    expect(inDialog('No tapes match your search.'), findsOneWidget);
    await tester.tap(find.byTooltip('Clear search'));
    await tester.pumpAndSettle();
    expect(inDialog('Night Drive'), findsOneWidget);
    await tester.tap(inDialog('Add 2'));
    await tester.pumpAndSettle();
    expect(dialog, findsNothing);
    expect(find.text('Night Drive'), findsOneWidget);
    expect(find.text('First Light'), findsOneWidget);
    expect(find.text('Secret Song'), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
