import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mediabrah/core/engine/download_engine.dart';
import 'package:mediabrah/core/engine/media_metadata.dart';
import 'package:mediabrah/core/links/media_link.dart';
import 'package:mediabrah/core/theme/cassette_theme.dart';
import 'package:mediabrah/features/downloads/download_queue.dart';
import 'package:mediabrah/features/downloads/download_service.dart';
import 'package:mediabrah/features/downloads/download_sheet.dart';

class _Engine extends UnavailableEngine {
  _Engine() : super('Downloads disabled in this test');
  Uri? requested;
  bool fail = false;

  @override
  Future<MediaMetadata> fetchMetadata(Uri url, {bool playlist = false}) async {
    requested = url;
    expect(playlist, isTrue);
    if (fail) throw const EngineException('offline');
    return MediaMetadata.fromJson({
      'id': 'PLtest',
      'title': 'Set',
      '_type': 'playlist',
      'entries': [
        {'id': 'abcdefghijk', 'title': 'First tape'},
        {'id': 'lmnopqrstuv', 'title': 'Second tape'},
      ],
    });
  }
}

void main() {
  Future<ProviderContainer> open(WidgetTester tester, _Engine engine) async {
    tester.view.physicalSize = const Size(900, 1800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final container = ProviderContainer.test(
      overrides: [
        downloadServiceProvider.overrideWithValue(DownloadService(engine)),
      ],
    );
    final queue = container.read(downloadQueueProvider.notifier);
    queue.setWifiOnly(true);
    queue.setOnWifi(false);
    final inspected = InspectedLink(
      link: MediaLinkParser.parse(
        'https://youtube.com/watch?v=abcdefghijk&list=PLtest',
      ),
      metadata: MediaMetadata.fromJson({
        'id': 'abcdefghijk',
        'title': 'First tape',
      }),
    );
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          theme: CassetteTheme.light(),
          home: Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                onPressed: () => showDownloadSheet(context, inspected),
                child: const Text('Open'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Whole playlist'));
    await tester.tap(find.text('Whole playlist'));
    await tester.pumpAndSettle();
    return container;
  }

  testWidgets('video-plus-playlist queues only chosen individual entries', (
    tester,
  ) async {
    final engine = _Engine();
    final container = await open(tester, engine);
    expect(
      engine.requested.toString(),
      'https://www.youtube.com/playlist?list=PLtest',
    );
    expect(find.text('Second tape'), findsOneWidget);
    await tester.tap(find.widgetWithText(CheckboxListTile, 'First tape'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Record 1 tape'));
    await tester.tap(find.text('Record 1 tape'));
    await tester.pumpAndSettle();
    final tasks = container.read(downloadQueueProvider).tasks;
    expect(tasks, hasLength(1));
    expect(tasks.single.title, 'Second tape');
    expect(tasks.single.url.queryParameters['v'], 'lmnopqrstuv');
    expect(tasks.single.playlist, isFalse);
  });

  testWidgets('failed playlist lookup can retry or return to single tape', (
    tester,
  ) async {
    final engine = _Engine()..fail = true;
    await open(tester, engine);
    expect(
      find.text('Could not load the playlist. Try again.'),
      findsOneWidget,
    );
    engine.fail = false;
    await tester.tap(find.text('Retry playlist'));
    await tester.pumpAndSettle();
    expect(find.text('Second tape'), findsOneWidget);
    await tester.tap(find.text('Whole playlist'));
    await tester.pumpAndSettle();
    expect(find.text('Start recording'), findsOneWidget);
    expect(find.text('Second tape'), findsNothing);
  });
}
