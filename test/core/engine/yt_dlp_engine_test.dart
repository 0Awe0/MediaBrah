import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:mediabrah/core/engine/download_engine.dart';
import 'package:mediabrah/core/engine/yt_dlp_engine.dart';

void main() {
  group('YtDlpEngine', () {
    test('fetches metadata and passes the expected flags', () async {
      final calls = <List<String>>[];
      final engine = YtDlpEngine(
        executablePath: r'C:\engine\yt-dlp.exe',
        ffmpegPath: r'C:\engine\ffmpeg.exe',
        runner: (arguments) async {
          calls.add(arguments);
          return ProcessResult(
            0,
            0,
            jsonEncode({
              'id': 'abc12345678',
              'title': 'Test tape',
              'webpage_url': 'https://www.youtube.com/watch?v=abc12345678',
            }),
            '',
          );
        },
      );

      final metadata = await engine.fetchMetadata(
        Uri.parse('https://youtu.be/abc12345678'),
      );

      expect(metadata.title, 'Test tape');
      expect(calls, hasLength(1));
      final arguments = calls.single;
      expect(arguments, contains('--dump-single-json'));
      expect(arguments, contains('--ignore-config'));
      expect(arguments, contains('--no-playlist'));
      expect(
        arguments,
        containsAllInOrder(['--ffmpeg-location', r'C:\engine\ffmpeg.exe']),
      );
      expect(arguments.last, 'https://youtu.be/abc12345678');
    });

    test('keeps playlists when asked', () async {
      final calls = <List<String>>[];
      final engine = YtDlpEngine(
        executablePath: 'yt-dlp',
        runner: (arguments) async {
          calls.add(arguments);
          return ProcessResult(
            0,
            0,
            jsonEncode({
              'id': 'PL1',
              'title': 'Set',
              'entries': [
                {'id': 'a', 'title': 'A'},
              ],
            }),
            '',
          );
        },
      );

      final metadata = await engine.fetchMetadata(
        Uri.parse('https://www.youtube.com/playlist?list=PL1'),
        playlist: true,
      );

      expect(calls.single, contains('--flat-playlist'));
      expect(calls.single, isNot(contains('--no-playlist')));
      expect(calls.single, isNot(contains('--ffmpeg-location')));
      expect(metadata.isPlaylist, isTrue);
    });

    test('surfaces stderr when the engine fails', () async {
      final engine = YtDlpEngine(
        executablePath: 'yt-dlp',
        runner: (arguments) async =>
            ProcessResult(0, 1, '', 'ERROR: Video unavailable\nERROR: nope\n'),
      );

      await expectLater(
        engine.fetchMetadata(Uri.parse('https://youtu.be/abc12345678')),
        throwsA(
          isA<EngineException>()
              .having((e) => e.message, 'message', contains('public'))
              .having(
                (e) => e.details,
                'details',
                contains('Video unavailable'),
              ),
        ),
      );
    });

    test('rejects unreadable output', () async {
      final engine = YtDlpEngine(
        executablePath: 'yt-dlp',
        runner: (arguments) async => ProcessResult(0, 0, 'not json', ''),
      );

      await expectLater(
        engine.fetchMetadata(Uri.parse('https://youtu.be/abc12345678')),
        throwsA(isA<EngineException>()),
      );
    });

    test('passes JavaScript runtime flags when configured', () async {
      final calls = <List<String>>[];
      final engine = YtDlpEngine(
        executablePath: 'yt-dlp',
        jsRuntimeArguments: const [
          '--js-runtimes',
          'node',
          '--js-runtimes',
          'quickjs',
        ],
        runner: (arguments) async {
          calls.add(arguments);
          return ProcessResult(
            0,
            0,
            jsonEncode({'id': 'abc12345678', 'title': 'Test tape'}),
            '',
          );
        },
      );

      await engine.fetchMetadata(
        Uri.parse('https://youtu.be/abc12345678'),
      );

      final arguments = calls.single;
      expect(
        arguments.where((argument) => argument == '--js-runtimes'),
        hasLength(2),
      );
      expect(arguments, contains('node'));
      expect(arguments, contains('quickjs'));
    });

    test('explains YouTube bot checks instead of a generic link error', () async {
      final engine = YtDlpEngine(
        executablePath: 'yt-dlp',
        runner: (arguments) async => ProcessResult(
          0,
          1,
          '',
          'ERROR: [youtube] abc12345678: Sign in to confirm you’re not a bot. '
              'Use --cookies-from-browser or --cookies for the authentication.',
        ),
      );

      await expectLater(
        engine.fetchMetadata(Uri.parse('https://youtu.be/abc12345678')),
        throwsA(
          isA<YouTubeBotCheckException>().having(
            (error) => error.message,
            'message',
            contains('sign-in check'),
          ),
        ),
      );
    });

    test('reads the version string', () async {
      final engine = YtDlpEngine(
        executablePath: 'yt-dlp',
        runner: (arguments) async {
          expect(arguments, ['--version']);
          return ProcessResult(0, 0, '2026.11.01\n', '');
        },
      );

      expect(await engine.version(), '2026.11.01');
    });
  });
}
