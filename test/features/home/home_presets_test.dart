import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mediabrah/core/engine/download_engine.dart';
import 'package:mediabrah/core/engine/media_metadata.dart';
import 'package:mediabrah/core/theme/cassette_theme.dart';
import 'package:mediabrah/features/downloads/download_queue.dart';
import 'package:mediabrah/features/downloads/download_service.dart';
import 'package:mediabrah/features/home/home_screen.dart';

class _Engine extends UnavailableEngine {
  _Engine({this.pending}) : super('Downloads disabled in this test');

  final Future<MediaMetadata>? pending;

  @override
  Future<MediaMetadata> fetchMetadata(Uri url, {bool playlist = false}) async {
    if (pending != null) return pending!;
    return MediaMetadata.fromJson({
      'id': 'abcdefghijk',
      'title': 'Preset test tape',
      'formats': [
        {'format_id': '18', 'height': 360, 'vcodec': 'avc1', 'acodec': 'aac'},
        {'format_id': '140', 'acodec': 'aac'},
      ],
    });
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final binding = TestWidgetsFlutterBinding.instance;

  void mockClipboard(String? text) {
    binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async => call.method == 'Clipboard.getData' && text != null
          ? {'text': text}
          : null,
    );
  }

  tearDown(() {
    binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      null,
    );
  });

  Future<ProviderContainer> pumpHome(
    WidgetTester tester, {
    DownloadService? service,
    Size size = const Size(900, 1800),
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final container = ProviderContainer.test(
      overrides: [
        downloadServiceProvider.overrideWithValue(
          service ?? DownloadService(_Engine()),
        ),
      ],
    );
    final queue = container.read(downloadQueueProvider.notifier);
    queue.setWifiOnly(true);
    queue.setOnWifi(false);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          theme: CassetteTheme.light(),
          home: const Scaffold(body: HomeScreen()),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    return container;
  }

  testWidgets('Audio only quick preset opens the sheet on MP3 and queues it', (
    tester,
  ) async {
    mockClipboard('https://www.youtube.com/watch?v=abcdefghijk');
    final container = await pumpHome(tester);

    await tester.ensureVisible(find.text('Audio only'));
    await tester.tap(find.text('Audio only'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));

    final mp3 = find.widgetWithText(ChoiceChip, 'MP3');
    expect(mp3, findsOneWidget);
    expect(tester.widget<ChoiceChip>(mp3).selected, isTrue);
    expect(find.widgetWithText(ChoiceChip, '1080p'), findsNothing);
    expect(find.text('BITRATE'), findsOneWidget);

    await tester.ensureVisible(find.text('Start recording'));
    await tester.tap(find.text('Start recording'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    final task = container.read(downloadQueueProvider).tasks.single;
    expect(task.preset.id, 'audio.mp3');
  });

  testWidgets('Smallest size quick preset selects the smallest video', (
    tester,
  ) async {
    mockClipboard('https://www.youtube.com/watch?v=abcdefghijk');
    await pumpHome(tester);

    await tester.ensureVisible(find.text('Smallest size'));
    await tester.tap(find.text('Smallest size'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));

    final smallest = find.widgetWithText(ChoiceChip, 'Smallest');
    expect(smallest, findsOneWidget);
    expect(tester.widget<ChoiceChip>(smallest).selected, isTrue);
  });

  testWidgets('quick presets explain an empty clipboard', (tester) async {
    mockClipboard(null);
    await pumpHome(tester);

    await tester.ensureVisible(find.text('Best quality'));
    await tester.tap(find.text('Best quality'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));

    expect(
      find.text('Copy a link first, then tap Best quality.'),
      findsOneWidget,
    );
    expect(find.text('SAVE AS'), findsNothing);
  });

  testWidgets('scrolling keeps pasted links and early recording controls', (
    tester,
  ) async {
    final preview = Completer<MediaMetadata>();
    final formats = Completer<MediaMetadata>();
    final container = await pumpHome(
      tester,
      size: const Size(390, 650),
      service: DownloadService(
        _Engine(pending: formats.future),
        previewYouTube: (_) => preview.future,
      ),
    );
    const url = 'https://www.youtube.com/watch?v=abcdefghijk';
    await tester.enterText(find.byType(TextField), url);
    await tester.tap(find.text('Get'));
    await tester.pump();

    final homeScroll = tester.state<ScrollableState>(
      find
          .descendant(
            of: find.byType(ListView),
            matching: find.byType(Scrollable),
          )
          .first,
    );
    homeScroll.position.jumpTo(homeScroll.position.maxScrollExtent);
    await tester.pump();
    expect(find.byType(TextField).hitTestable(), findsNothing);

    const metadata = MediaMetadata(id: 'abcdefghijk', title: 'Fast preview');
    preview.complete(metadata);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 450));
    final record = find.text('Start recording');
    final video = find.text('Fast preview');
    expect(video.hitTestable(), findsOneWidget);
    expect(record.hitTestable(), findsOneWidget);
    final buttonPosition = tester.getCenter(record);
    final options = find.byType(SingleChildScrollView).hitTestable();
    await tester.drag(options, const Offset(0, 500));
    await tester.pump(const Duration(milliseconds: 450));
    await tester.drag(options, const Offset(0, -500));
    await tester.pump(const Duration(milliseconds: 450));
    expect(tester.getCenter(record), buttonPosition);
    expect(video.hitTestable(), findsOneWidget);

    await tester.tap(record);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 450));
    expect(
      container.read(downloadQueueProvider).tasks.single.title,
      'Fast preview',
    );
    formats.complete(metadata);
    await tester.pump();
  });
}
