import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mediabrah/core/engine/download_engine.dart';
import 'package:mediabrah/core/engine/media_metadata.dart';
import 'package:mediabrah/core/theme/cassette_theme.dart';
import 'package:mediabrah/features/downloads/download_service.dart';
import 'package:mediabrah/features/downloads/link_intake.dart';

class _PreviewEngine extends UnavailableEngine {
  const _PreviewEngine() : super('Downloads disabled in this test');

  @override
  Future<MediaMetadata> fetchMetadata(Uri url, {bool playlist = false}) async =>
      const MediaMetadata(id: 'abcdefghijk', title: 'Shared tape');
}

void main() {
  final binding = TestWidgetsFlutterBinding.ensureInitialized();
  const shares = MethodChannel('mediabrah/share');

  tearDown(() {
    debugDefaultTargetPlatformOverride = null;
    binding.defaultBinaryMessenger.setMockMethodCallHandler(shares, null);
    binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      null,
    );
  });

  Future<void> mount(WidgetTester tester, {DownloadService? service}) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          if (service != null)
            downloadServiceProvider.overrideWithValue(service),
        ],
        child: MaterialApp(
          theme: CassetteTheme.light(),
          home: const Scaffold(body: LinkIntake(child: Text('Shelf'))),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('Windows offers new clipboard URLs once on focus', (
    tester,
  ) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    var text = 'https://youtu.be/abcdefghijk';
    binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async =>
          call.method == 'Clipboard.getData' ? {'text': text} : null,
    );
    await mount(tester);
    expect(find.text('Clipboard link: youtube.com'), findsOneWidget);
    await tester.tap(find.text('Dismiss'));
    await tester.pumpAndSettle();
    binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();
    expect(find.text('Inspect link'), findsNothing);

    text = 'Look at this https://vimeo.com/123456';
    binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();
    expect(find.text('Clipboard link: vimeo.com'), findsOneWidget);
  });

  testWidgets(
    'Android drains cold and warm shares and deduplicates pending links',
    (tester) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.android;
      addTearDown(() => debugDefaultTargetPlatformOverride = null);
      var pending = [
        'https://youtu.be/abcdefghijk',
        'https://youtu.be/abcdefghijk',
      ];
      binding.defaultBinaryMessenger.setMockMethodCallHandler(shares, (
        call,
      ) async {
        expect(call.method, 'takeSharedTexts');
        final result = pending;
        pending = [];
        return result;
      });
      await mount(tester);
      expect(find.text('Shared link: youtube.com'), findsOneWidget);

      pending = ['https://vimeo.com/123456'];
      await binding.defaultBinaryMessenger.handlePlatformMessage(
        shares.name,
        const StandardMethodCodec().encodeMethodCall(
          const MethodCall('sharesAvailable'),
        ),
        (_) {},
      );
      await tester.pumpAndSettle();
      expect(find.text('Shared link: youtube.com (2 waiting)'), findsOneWidget);
      await tester.tap(find.text('Dismiss'));
      await tester.pumpAndSettle();
      expect(find.text('Shared link: vimeo.com'), findsOneWidget);
    },
  );

  testWidgets('invalid shared text has a dismissible explanation', (
    tester,
  ) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    binding.defaultBinaryMessenger.setMockMethodCallHandler(
      shares,
      (_) async => ['just some words'],
    );
    await mount(tester);
    expect(
      find.text('That share has no usable video or audio link.'),
      findsOneWidget,
    );
    expect(find.text('Inspect link'), findsNothing);
    await tester.tap(find.text('Dismiss'));
    await tester.pumpAndSettle();
    expect(find.byType(MaterialBanner), findsNothing);
    expect(find.text('Shelf'), findsOneWidget);
  });

  testWidgets('cancelling the recording options keeps the shared link', (
    tester,
  ) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    binding.defaultBinaryMessenger.setMockMethodCallHandler(
      shares,
      (_) async => ['https://youtu.be/abcdefghijk'],
    );
    await mount(tester, service: DownloadService(const _PreviewEngine()));
    await tester.tap(find.text('Inspect link'));
    await tester.pumpAndSettle();
    expect(find.text('Shared tape'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(find.text('Shared link: youtube.com'), findsOneWidget);
    expect(find.text('Inspect link'), findsOneWidget);
  });
}
