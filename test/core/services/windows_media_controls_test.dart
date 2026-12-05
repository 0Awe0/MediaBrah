import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mediabrah/core/services/windows_media_controls.dart';

void main() {
  final binding = TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('mediabrah/smtc');

  tearDown(() {
    binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, null);
  });

  testWidgets('publishes playback metadata to the Windows media flyout', (
    tester,
  ) async {
    MethodCall? sent;
    binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, (
      call,
    ) async {
      sent = call;
      return null;
    });

    final controls = WindowsMediaControls(channel: channel);
    addTearDown(controls.dispose);
    await controls.update(
      title: 'Deck Tape',
      artist: 'Tape Artist',
      album: 'MediaBrah',
      thumbnail: 'file:///C:/media/cover.png',
      duration: const Duration(seconds: 100),
      position: const Duration(seconds: 10),
      playing: true,
      canNext: true,
      canPrevious: false,
    );

    expect(sent?.method, 'update');
    final args = sent!.arguments as Map<Object?, Object?>;
    expect(args['title'], 'Deck Tape');
    expect(args['artist'], 'Tape Artist');
    expect(args['album'], 'MediaBrah');
    expect(args['thumbnail'], 'file:///C:/media/cover.png');
    expect(args['durationMs'], 100000);
    expect(args['positionMs'], 10000);
    expect(args['playing'], isTrue);
    expect(args['canNext'], isTrue);
    expect(args['canPrevious'], isFalse);
  });

  testWidgets('forwards hardware media buttons to the deck', (tester) async {
    binding.defaultBinaryMessenger.setMockMethodCallHandler(
      channel,
      (_) async => null,
    );

    final pressed = <String>[];
    final seeks = <Duration>[];
    final controls = WindowsMediaControls(
      channel: channel,
      onButton: pressed.add,
      onSeek: seeks.add,
    );
    addTearDown(controls.dispose);

    await binding.defaultBinaryMessenger.handlePlatformMessage(
      channel.name,
      const StandardMethodCodec().encodeMethodCall(
        const MethodCall('button', 'next'),
      ),
      (_) {},
    );
    await binding.defaultBinaryMessenger.handlePlatformMessage(
      channel.name,
      const StandardMethodCodec().encodeMethodCall(
        const MethodCall('seek', 45000),
      ),
      (_) {},
    );
    await tester.pump();

    expect(pressed, ['next']);
    expect(seeks, [const Duration(seconds: 45)]);
  });

  testWidgets('clear removes the flyout and channel errors are ignored', (
    tester,
  ) async {
    final methods = <String>[];
    binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, (
      call,
    ) async {
      methods.add(call.method);
      if (call.method == 'clear') {
        throw PlatformException(code: 'unavailable');
      }
      return null;
    });

    final controls = WindowsMediaControls(channel: channel);
    addTearDown(controls.dispose);
    await controls.clear();

    expect(methods, ['clear']);
  });
}
