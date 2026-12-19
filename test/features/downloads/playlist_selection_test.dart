import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mediabrah/core/engine/download_engine.dart';
import 'package:mediabrah/core/engine/media_metadata.dart';
import 'package:mediabrah/core/links/media_link.dart';
import 'package:mediabrah/core/theme/cassette_theme.dart';
import 'package:mediabrah/features/downloads/download_presets.dart';
import 'package:mediabrah/features/downloads/download_queue.dart';
import 'package:mediabrah/features/downloads/download_service.dart';
import 'package:mediabrah/features/downloads/download_sheet.dart';

class _Engine extends UnavailableEngine {
  _Engine() : super('Downloads disabled in this test');
  Uri? requested;
  bool fail = false;
  bool firstUnavailable = false;

  @override
  Future<MediaMetadata> fetchMetadata(Uri url, {bool playlist = false}) async {
    requested = url;
    expect(playlist, isTrue);
    if (fail) throw const EngineException('offline');
    return MediaMetadata(
      id: 'PLtest',
      title: 'Set',
      entries: [
        MediaMetadata(
          id: 'abcdefghijk',
          title: 'First tape',
          downloadUnavailableReason: firstUnavailable ? 'No streams' : null,
        ),
        const MediaMetadata(id: 'lmnopqrstuv', title: 'Second tape'),
      ],
    );
  }
}

void main() {
  Future<ProviderContainer> open(
    WidgetTester tester,
    _Engine engine, {
    bool selectPlaylist = true,
    InspectedLink? page,
    Future<MediaMetadata> Function()? loadFullMetadata,
  }) async {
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
    final inspected =
        page ??
        InspectedLink(
          link: MediaLinkParser.parse(
            'https://youtube.com/watch?v=abcdefghijk&list=PLtest',
          ),
          metadata: MediaMetadata.fromJson({
            'id': 'abcdefghijk',
            'title': 'First tape',
            'formats': [
              {
                'format_id': '18',
                'height': 360,
                'vcodec': 'avc1',
                'acodec': 'aac',
              },
              {'format_id': '137', 'height': 1080, 'vcodec': 'avc1'},
              {'format_id': '140', 'acodec': 'aac'},
            ],
          }),
          loadFullMetadata: loadFullMetadata,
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
    if (selectPlaylist) {
      await tester.ensureVisible(find.text('Whole playlist'));
      await tester.tap(find.text('Whole playlist'));
      await tester.pumpAndSettle();
    }
    return container;
  }

  testWidgets('embedded videos queue only the selected original page index', (
    tester,
  ) async {
    final link = MediaLinkParser.parse('https://example.org/article');
    final page = InspectedLink(
      link: link,
      metadata: MediaMetadata.fromJson({
        'title': 'Page',
        'entries': [
          for (final index in [1, 3])
            {
              'title': 'Clip $index',
              'playlist_index': index,
              'webpage_url': link.uri.toString(),
              'formats': [
                {'url': 'https://example.org/$index.mp4', 'ext': 'mp4'},
              ],
            },
        ],
      }),
    );
    final container = await open(
      tester,
      _Engine(),
      selectPlaylist: false,
      page: page,
    );
    await tester.ensureVisible(find.text('Clip 1'));
    await tester.tap(find.text('Clip 1'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Record 1 tape'));
    await tester.tap(find.text('Record 1 tape'));
    await tester.pumpAndSettle();
    final task = container.read(downloadQueueProvider).tasks.single;
    expect(task.url, link.uri);
    expect(task.title, 'Clip 3');
    expect(task.preset, DownloadPreset.videoBest);
    expect(task.extraArguments, containsAllInOrder(['--playlist-items', '3']));
  });

  testWidgets('only reported video resolutions are shown and queued', (
    tester,
  ) async {
    final container = await open(tester, _Engine(), selectPlaylist: false);
    expect(find.widgetWithText(ChoiceChip, '360p'), findsOneWidget);
    expect(find.widgetWithText(ChoiceChip, '1080p'), findsOneWidget);
    expect(find.widgetWithText(ChoiceChip, '720p'), findsNothing);
    await tester.tap(find.widgetWithText(ChoiceChip, '1080p'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Start recording'));
    await tester.tap(find.text('Start recording'));
    await tester.pumpAndSettle();

    final task = container.read(downloadQueueProvider).tasks.single;
    expect(task.preset, DownloadPreset.video1080);
  });

  testWidgets(
    'preview quality choices are updated without silently changing the selection',
    (tester) async {
      final details = Completer<MediaMetadata>();
      final container = await open(
        tester,
        _Engine(),
        selectPlaylist: false,
        loadFullMetadata: () => details.future,
      );
      final pending720p = find.widgetWithText(ChoiceChip, '720p');
      expect(pending720p, findsOneWidget);
      await tester.tap(pending720p);
      await tester.pumpAndSettle();

      details.complete(
        const MediaMetadata(
          id: 'abcdefghijk',
          title: 'Portrait tape',
          formats: [
            MediaFormat(
              formatId: 'portrait',
              ext: 'mp4',
              width: 360,
              height: 640,
              videoCodec: 'avc1',
              audioCodec: 'aac',
            ),
          ],
        ),
      );
      await tester.pumpAndSettle();
      expect(pending720p, findsNothing);
      expect(
        find.text('720p is unavailable. Choose another quality.'),
        findsOneWidget,
      );
      expect(container.read(downloadQueueProvider).tasks, isEmpty);

      await tester.tap(find.widgetWithText(ChoiceChip, '360p'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Start recording'));
      await tester.pumpAndSettle();
      expect(
        container.read(downloadQueueProvider).tasks.single.preset,
        DownloadPreset.video360,
      );
    },
  );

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
    expect(find.widgetWithText(ChoiceChip, '1080p'), findsNothing);
    expect(find.widgetWithText(ChoiceChip, 'Best'), findsOneWidget);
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

  testWidgets(
    'All never queues a playlist entry without downloadable streams',
    (tester) async {
      final container = await open(tester, _Engine()..firstUnavailable = true);
      final first = tester.widget<CheckboxListTile>(
        find.widgetWithText(CheckboxListTile, 'First tape'),
      );
      expect(first.value, isFalse);
      expect(first.onChanged, isNull);
      await tester.tap(find.widgetWithText(TextButton, 'All'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Record 1 tape'));
      await tester.tap(find.text('Record 1 tape'));
      await tester.pumpAndSettle();
      expect(
        container.read(downloadQueueProvider).tasks.single.title,
        'Second tape',
      );
    },
  );

  testWidgets('playlist downloads ignore trim and get independent extras', (
    tester,
  ) async {
    final container = await open(tester, _Engine(), selectPlaylist: false);
    await tester.ensureVisible(find.text('Trim this tape'));
    await tester.tap(find.widgetWithText(SwitchListTile, 'Trim this tape'));
    await tester.pumpAndSettle();
    await tester.enterText(find.widgetWithText(TextField, 'Start'), '0:10');
    await tester.enterText(find.widgetWithText(TextField, 'End'), '0:20');
    await tester.ensureVisible(find.text('Whole playlist'));
    await tester.tap(find.text('Whole playlist'));
    await tester.pumpAndSettle();
    expect(find.text('Available for single tapes only'), findsOneWidget);
    await tester.ensureVisible(find.text('Record 2 tapes'));
    await tester.tap(find.text('Record 2 tapes'));
    await tester.pumpAndSettle();

    final tasks = container.read(downloadQueueProvider).tasks;
    expect(tasks, hasLength(2));
    expect(
      tasks.every(
        (task) => !task.extraArguments.contains('--download-sections'),
      ),
      isTrue,
    );
    expect(
      identical(tasks[0].extraArguments, tasks[1].extraArguments),
      isFalse,
    );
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
