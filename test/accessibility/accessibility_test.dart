import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mediabrah/app.dart';
import 'package:mediabrah/core/models/media_item.dart';
import 'package:mediabrah/core/models/playlist.dart';
import 'package:mediabrah/core/theme/cassette_theme.dart';
import 'package:mediabrah/core/theme/theme_settings.dart';
import 'package:mediabrah/features/library/library_provider.dart';
import 'package:mediabrah/features/library/library_screen.dart';
import 'package:mediabrah/features/playlists/playlist_provider.dart';
import 'package:mediabrah/features/playlists/playlists_screen.dart';
import 'package:mediabrah/features/playlists/smart_playlist_screen.dart';

/// Accessibility guard rails: every primary surface must keep tappable
/// controls labelled and at least 48 dp, and all text must clear WCAG AA
/// contrast in every theme and at 2x text scale.

class _Library extends LibraryNotifier {
  @override
  LibraryState build() => LibraryState(
    items: [
      for (final id in ['alpha', 'bravo', 'video', 'private'])
        MediaItem(
          id: id,
          title: id,
          localPath: '$id.mp4',
          kind: id == 'video' ? MediaKind.video : MediaKind.audio,
          format: 'mp4',
          createdAt: DateTime(2026),
          isFavorite: true,
          channel: 'Someone',
          isPrivate: id == 'private',
        ),
    ],
  );
}

class _Playlists extends PlaylistNotifier {
  @override
  PlaylistState build() => const PlaylistState();
}

class _SeededPlaylists extends PlaylistNotifier {
  @override
  PlaylistState build() => PlaylistState(
    playlists: [
      Playlist(
        id: 'mix',
        name: 'Road trip',
        description: 'Windows down',
        itemIds: const ['alpha', 'bravo', 'video'],
        createdAt: DateTime(2026),
        updatedAt: DateTime(2026),
      ),
    ],
  );
}

Future<void> _audit(WidgetTester tester) async {
  await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
  await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
  await expectLater(tester, meetsGuideline(textContrastGuideline));
}

/// Enables semantics, runs [body], and always releases the handle before the
/// end-of-test check.
Future<void> _withSemantics(
  WidgetTester tester,
  Future<void> Function() body,
) async {
  final handle = tester.ensureSemantics();
  try {
    await body();
  } finally {
    handle.dispose();
  }
}

Widget _host(
  Widget child, {
  bool dark = false,
  PlaylistNotifier Function()? playlists,
}) {
  return ProviderScope(
    overrides: [
      libraryProvider.overrideWith(_Library.new),
      playlistProvider.overrideWith(playlists ?? _Playlists.new),
    ],
    child: MaterialApp(
      theme: dark ? CassetteTheme.dark() : CassetteTheme.light(),
      home: Scaffold(body: child),
    ),
  );
}

/// `pumpAndSettle` plus one extra frame so lazily compiled semantics nodes are
/// populated before the guidelines walk the tree.
Future<void> _settle(WidgetTester tester) async {
  await tester.pumpAndSettle();
  await tester.pump();
}

Future<void> _openTab(WidgetTester tester, String label) async {
  await tester.tap(find.byTooltip(label));
  await _settle(tester);
  expect(find.text(_tabMarkers[label]!), findsWidgets);
}

const _navTabs = <String>[
  'Home',
  'Downloads',
  'Library',
  'Playlists',
  'Settings',
];

const _tabMarkers = <String, String>{
  'Home': "Paste a link, I'll tape it!",
  'Downloads': 'No tapes recording',
  'Library': 'YOUR SHELF OF TAPES',
  'Playlists': 'MIXTAPE SHELF',
  'Settings': 'TUNE THE DECK',
};

void main() {
  testWidgets('app shell meets guidelines in every theme', (tester) async {
    await _withSemantics(tester, () async {
      await tester.pumpWidget(const ProviderScope(child: MediaBrahApp()));
      await _settle(tester);
      final container = ProviderScope.containerOf(
        tester.element(find.byType(MediaBrahApp)),
      );

      for (final mode in [
        CassetteThemeMode.light,
        CassetteThemeMode.dark,
        CassetteThemeMode.amoled,
      ]) {
        container.read(themeSettingsProvider.notifier).setMode(mode);
        await _settle(tester);
        await _openTab(tester, _navTabs.first);
        await _audit(tester);
        for (final label in _navTabs.skip(1)) {
          await _openTab(tester, label);
          await _audit(tester);
        }
      }
    });
  });

  testWidgets('app shell survives 2x text on every tab', (tester) async {
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

    await _withSemantics(tester, () async {
      await tester.pumpWidget(const ProviderScope(child: MediaBrahApp()));
      await _settle(tester);
      await _audit(tester);
      for (final label in _navTabs.skip(1)) {
        await _openTab(tester, label);
        await _audit(tester);
      }
    });
  });

  for (final dark in [false, true]) {
    final mode = dark ? 'dark' : 'light';

    testWidgets('library meets guidelines, $mode grid and list', (
      tester,
    ) async {
      await _withSemantics(tester, () async {
        await tester.pumpWidget(_host(const LibraryScreen(), dark: dark));
        await _settle(tester);
        await _audit(tester);
        await tester.tap(find.byIcon(Icons.view_list_rounded));
        await _settle(tester);
        await _audit(tester);
      });
    });

    testWidgets('smart mixtape meets guidelines, $mode', (tester) async {
      await _withSemantics(tester, () async {
        await tester.pumpWidget(
          _host(
            const SmartPlaylistScreen(mixtape: SmartMixtape.favorites),
            dark: dark,
          ),
        );
        await _settle(tester);
        await _audit(tester);
      });
    });

    testWidgets('mixtape shelf and detail meet guidelines, $mode', (
      tester,
    ) async {
      await _withSemantics(tester, () async {
        await tester.pumpWidget(
          _host(
            const PlaylistsScreen(),
            dark: dark,
            playlists: _SeededPlaylists.new,
          ),
        );
        await _settle(tester);
        await _audit(tester);

        await tester.tap(find.byTooltip('Create playlist'));
        await _settle(tester);
        await _audit(tester);
        await tester.tap(find.text('Cancel'));
        await _settle(tester);

        await tester.tap(find.text('Road trip'));
        await _settle(tester);
        await _audit(tester);
      });
    });
  }

  testWidgets('library holds up at 2x text', (tester) async {
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

    await _withSemantics(tester, () async {
      await tester.pumpWidget(_host(const LibraryScreen()));
      await _settle(tester);
      await _audit(tester);
      await tester.tap(find.byIcon(Icons.view_list_rounded));
      await _settle(tester);
      await _audit(tester);
    });
  });

  testWidgets('settings meets guidelines for every accent preset', (
    tester,
  ) async {
    await _withSemantics(tester, () async {
      await tester.pumpWidget(const ProviderScope(child: MediaBrahApp()));
      await _settle(tester);
      await _openTab(tester, 'Settings');
      await _audit(tester);
      for (final name in ['Coral', 'Mustard', 'Teal', 'Purple', 'Blue']) {
        await tester.tap(find.bySemanticsLabel('$name accent'));
        await _settle(tester);
        await _audit(tester);
      }
    });
  });
}
