import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mediabrah/app.dart';
import 'package:mediabrah/core/models/playlist.dart';
import 'package:mediabrah/core/storage/playlist_repository.dart';
import 'package:mediabrah/core/theme/cassette_tokens.dart';
import 'package:mediabrah/core/theme/theme_settings.dart';
import 'package:mediabrah/features/library/library_provider.dart';
import 'package:mediabrah/features/playlists/playlist_detail_screen.dart';
import 'package:mediabrah/features/playlists/playlist_provider.dart';
import 'package:mediabrah/features/playlists/save_queue_dialog.dart';
import 'package:mediabrah/widgets/navigation/cassette_navigation.dart';

class _MemoryPlaylistRepository extends Fake implements PlaylistRepository {
  final _playlists = {
    'saved': Playlist(
      id: 'saved',
      name: 'Saved mixtape',
      createdAt: DateTime(2026),
    ),
  };

  @override
  List<Playlist> loadAllSync() => _playlists.values.toList();

  @override
  Future<List<Playlist>> loadAll() async => loadAllSync();

  @override
  Future<void> upsert(Playlist playlist) async {
    _playlists[playlist.id] = playlist;
  }
}

void main() {
  testWidgets('a mix is saved only on confirmation and keeps playback order', (
    tester,
  ) async {
    final repo = _MemoryPlaylistRepository();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [playlistRepositoryProvider.overrideWithValue(repo)],
        child: MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                onPressed: () => showDialog<String>(
                  context: context,
                  builder: (_) => const SaveQueueDialog(ids: ['c', 'a', 'b']),
                ),
                child: const Text('Open'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(repo.loadAllSync(), hasLength(1));
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'Evening mix');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(repo.loadAllSync().last.name, 'Evening mix');
    expect(repo.loadAllSync().last.itemIds, ['c', 'a', 'b']);
  });

  testWidgets(
    'Reduce motion applies immediately, persists, and honors the OS',
    (tester) async {
      tester.view.physicalSize = const Size(800, 1000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(const ProviderScope(child: MediaBrahApp()));
      await tester.pumpAndSettle();
      await tester.tap(find.byIcon(Icons.settings_outlined));
      await tester.pumpAndSettle();
      final setting = find.widgetWithText(SwitchListTile, 'Reduce motion');
      await tester.tap(setting);
      await tester.pumpAndSettle();
      expect(tester.widget<SwitchListTile>(setting).value, isTrue);
      final nav = tester.element(find.byType(CassetteBottomNav));
      expect(MediaQuery.disableAnimationsOf(nav), isTrue);
      expect(
        tester
            .widget<MaterialApp>(find.byType(MaterialApp))
            .themeAnimationDuration,
        Duration.zero,
      );
      Duration pageDuration() =>
          Theme.of(nav)
              .pageTransitionsTheme
              .builders[TargetPlatform.android]!
              .transitionDuration;
      expect(pageDuration(), Duration.zero);
      final restarted = ProviderContainer.test();
      expect(restarted.read(themeSettingsProvider).reduceMotion, isTrue);

      tester.platformDispatcher.accessibilityFeaturesTestValue =
          const FakeAccessibilityFeatures(disableAnimations: true);
      addTearDown(
        tester.platformDispatcher.clearAccessibilityFeaturesTestValue,
      );
      await tester.tap(setting);
      await tester.pumpAndSettle();
      expect(tester.widget<SwitchListTile>(setting).value, isFalse);
      expect(MediaQuery.disableAnimationsOf(nav), isTrue);
      tester.platformDispatcher.clearAccessibilityFeaturesTestValue();
      await tester.pumpAndSettle();
      expect(MediaQuery.disableAnimationsOf(nav), isFalse);
      expect(pageDuration(), CassetteMotion.fast);
    },
  );

  testWidgets('text size and density apply immediately and persist', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(800, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(const ProviderScope(child: MediaBrahApp()));
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.settings_outlined));
    await tester.pumpAndSettle();

    final nav = tester.element(find.byType(CassetteBottomNav));
    final baseSize = Theme.of(nav).textTheme.bodyMedium!.fontSize!;

    await tester.ensureVisible(find.text('LARGE'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('LARGE'));
    await tester.pumpAndSettle();
    expect(Theme.of(nav).textTheme.bodyMedium!.fontSize, greaterThan(baseSize));

    await tester.ensureVisible(find.text('COMPACT'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('COMPACT'));
    await tester.pumpAndSettle();
    expect(Theme.of(nav).visualDensity, VisualDensity.compact);

    final restarted = ProviderContainer.test();
    final restored = restarted.read(themeSettingsProvider);
    expect(restored.textSize, CassetteTextSize.large);
    expect(restored.density, CassetteDensity.compact);
  });

  testWidgets('home renders and the bottom navigation switches tabs', (
    tester,
  ) async {
    await tester.pumpWidget(const ProviderScope(child: MediaBrahApp()));
    await tester.pumpAndSettle();

    expect(find.text('MediaBrah'), findsOneWidget);
    expect(find.text("Paste a link, I'll tape it!"), findsOneWidget);
    expect(find.byType(CassetteBottomNav), findsOneWidget);

    final logo = tester.widget<Image>(
      find.byWidgetPredicate(
        (widget) =>
            widget is Image &&
            widget.image is AssetImage &&
            (widget.image as AssetImage).assetName ==
                'assets/icons/mediabrah.png',
      ),
    );
    expect(logo.width, 52);
    expect(logo.semanticLabel, 'MediaBrah logo');

    await tester.tap(find.byIcon(Icons.download_outlined));
    await tester.pumpAndSettle();

    expect(find.text('No tapes recording'), findsOneWidget);
  });

  testWidgets('wide layouts use the rail instead of the bottom bar', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1360, 860);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(const ProviderScope(child: MediaBrahApp()));
    await tester.pumpAndSettle();

    expect(find.byType(CassetteNavRail), findsOneWidget);
    expect(find.byType(CassetteBottomNav), findsNothing);

    await tester.tap(find.byIcon(Icons.video_library_outlined));
    await tester.pumpAndSettle();

    expect(find.text('YOUR SHELF OF TAPES'), findsOneWidget);
  });

  testWidgets('Library shows saved playlists and opens a newly created one', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          playlistRepositoryProvider.overrideWithValue(
            _MemoryPlaylistRepository(),
          ),
        ],
        child: const MediaBrahApp(),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byIcon(Icons.video_library_outlined));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(ChoiceChip, 'PLAYLISTS'));
    await tester.pumpAndSettle();
    expect(find.text('Saved mixtape'), findsOneWidget);

    await tester.tap(find.byIcon(Icons.queue_music_outlined));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Create playlist'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byType(TextField),
      'New mixtape from Playlists',
    );
    await tester.tap(find.widgetWithText(FilledButton, 'Create'));
    await tester.pumpAndSettle();

    await tester.tap(find.byIcon(Icons.video_library_outlined));
    await tester.pumpAndSettle();
    final newPlaylist = find.text('New mixtape from Playlists');
    expect(newPlaylist, findsOneWidget);
    await tester.tap(newPlaylist);
    await tester.pumpAndSettle();
    final details = tester.widget<PlaylistDetailScreen>(
      find.byType(PlaylistDetailScreen),
    );
    expect(details.playlist.name, 'New mixtape from Playlists');
  });

  testWidgets('backgrounding the app locks the private vault', (tester) async {
    await tester.pumpWidget(const ProviderScope(child: MediaBrahApp()));
    await tester.pumpAndSettle();

    final container = ProviderScope.containerOf(
      tester.element(find.byType(MediaBrahApp)),
    );
    container.read(libraryProvider.notifier).unlockVault();
    expect(container.read(libraryProvider).vaultUnlocked, isTrue);

    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    await tester.pump();
    expect(container.read(libraryProvider).vaultUnlocked, isFalse);

    addTearDown(
      () => tester.binding.handleAppLifecycleStateChanged(
        AppLifecycleState.resumed,
      ),
    );
  });
}
