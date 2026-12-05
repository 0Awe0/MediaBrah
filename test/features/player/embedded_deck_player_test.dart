import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mediabrah/core/models/media_item.dart';
import 'package:mediabrah/core/player/deck_playback.dart';
import 'package:mediabrah/core/theme/cassette_theme.dart';
import 'package:mediabrah/features/player/embedded_deck_player.dart';

class _FakeDeck extends ChangeNotifier implements DeckPlaybackController {
  _FakeDeck(this.item);

  MediaItem? item;
  @override
  bool playing = false;
  @override
  bool loading = false;
  @override
  String? error;
  @override
  Duration position = const Duration(seconds: 10);
  @override
  Duration? duration = const Duration(seconds: 100);

  int toggles = 0;
  int stops = 0;
  final List<Duration> skips = [];
  final List<Duration> seeks = [];

  @override
  MediaItem? get current => item;

  @override
  Future<void> playItem(MediaItem item) async {
    this.item = item;
    notifyListeners();
  }

  @override
  Future<void> seek(Duration position) async {
    seeks.add(position);
    this.position = position;
    notifyListeners();
  }

  @override
  Future<void> skip(Duration offset) async {
    skips.add(offset);
  }

  @override
  Future<void> stop() async {
    stops++;
    item = null;
    notifyListeners();
  }

  @override
  Future<void> toggle() async {
    toggles++;
    playing = !playing;
    notifyListeners();
  }
}

void main() {
  MediaItem audio() => MediaItem(
    id: 'a1',
    title: 'Deck Tape',
    localPath: r'C:\media\Deck Tape.mp3',
    kind: MediaKind.audio,
    format: 'mp3',
    createdAt: DateTime(2026),
    durationSeconds: 100,
    channel: 'Tape Artist',
  );

  testWidgets('embedded deck shows the current tape and controls', (
    tester,
  ) async {
    final deck = _FakeDeck(audio());
    var expanded = 0;
    var favoriteToggles = 0;

    await tester.pumpWidget(
      MaterialApp(
        theme: CassetteTheme.light(),
        home: Scaffold(
          body: SizedBox(
            width: 340,
            child: EmbeddedDeckPlayer(
              controller: deck,
              favorite: false,
              onExpand: () => expanded++,
              onToggleFavorite: () => favoriteToggles++,
            ),
          ),
        ),
      ),
    );

    expect(find.text('NOW PLAYING'), findsOneWidget);
    expect(find.text('Deck Tape'), findsOneWidget);
    expect(find.text('00:10'), findsOneWidget);
    expect(find.text('01:40'), findsOneWidget);

    await tester.tap(find.byTooltip('Play'));
    await tester.pump();
    expect(deck.toggles, 1);
    expect(find.byTooltip('Pause'), findsOneWidget);

    await tester.tap(find.byTooltip('Forward 10 seconds'));
    expect(deck.skips.single, const Duration(seconds: 10));

    await tester.tap(find.byTooltip('Add to favorites'));
    expect(favoriteToggles, 1);

    await tester.tap(find.byTooltip('Open full player'));
    expect(expanded, 1);

    await tester.tap(find.byTooltip('Stop this tape'));
    await tester.pump();
    expect(deck.stops, 1);
    expect(find.text('NOW PLAYING'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('embedded deck offers retry when playback fails', (tester) async {
    final deck = _FakeDeck(audio())
      ..error = 'Could not play this tape.'
      ..loading = true;

    await tester.pumpWidget(
      MaterialApp(
        theme: CassetteTheme.light(),
        home: Scaffold(
          body: SizedBox(
            width: 340,
            child: EmbeddedDeckPlayer(controller: deck),
          ),
        ),
      ),
    );

    expect(find.text('Could not play this tape.'), findsOneWidget);
    expect(find.text('Try again'), findsOneWidget);
    expect(find.byType(LinearProgressIndicator), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
