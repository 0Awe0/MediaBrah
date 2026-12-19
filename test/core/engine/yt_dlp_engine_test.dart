import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:mediabrah/core/engine/download_engine.dart';
import 'package:mediabrah/core/engine/download_job.dart';
import 'package:mediabrah/core/engine/yt_dlp_engine.dart';

class _TestStdin extends Fake implements IOSink {
  final bytes = <int>[];
  bool closed = false;

  @override
  void add(List<int> data) => bytes.addAll(data);

  @override
  Future<void> close() async => closed = true;
}

class _TestDownloadProcess extends Fake implements Process {
  @override
  final _TestStdin stdin = _TestStdin();

  @override
  Stream<List<int>> get stdout => const Stream.empty();

  @override
  Stream<List<int>> get stderr => const Stream.empty();

  @override
  Future<int> get exitCode async => 0;
}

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
      expect(arguments, containsAllInOrder(['--sleep-requests', '1']));
      expect(
        arguments,
        containsAllInOrder(['--ffmpeg-location', r'C:\engine\ffmpeg.exe']),
      );
      expect(arguments.last, 'https://youtu.be/abc12345678');
    });

    test(
      'Android-style YouTube requests omit the extra per-request delay',
      () async {
        final calls = <List<String>>[];
        final engine = YtDlpEngine(
          executablePath: 'yt-dlp',
          paceYouTubeRequests: false,
          runner: (arguments) async {
            calls.add(arguments);
            return ProcessResult(
              0,
              0,
              '{"id":"abc12345678","title":"Test tape"}',
              '',
            );
          },
          startProcess: (arguments) async {
            calls.add(arguments);
            throw ProcessException('yt-dlp', arguments);
          },
        );
        final url = Uri.parse('https://youtu.be/abc12345678');
        final metadata = await engine.fetchMetadata(url);
        expect(metadata.title, 'Test tape');
        await expectLater(
          engine.startDownload(
            DownloadJob(
              url: url,
              formatSelector: 'ba/b',
              outputTemplate: '%(title)s.%(ext)s',
            ),
          ),
          throwsA(isA<EngineException>()),
        );
        expect(calls, hasLength(2));
        for (final arguments in calls) {
          expect(arguments, isNot(contains('--sleep-requests')));
        }
      },
    );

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

    test(
      'a recording waits for and reuses the in-progress YouTube inspection',
      () async {
        final url = Uri.parse('https://www.youtube.com/watch?v=abc12345678');
        final json = jsonEncode({
          'id': 'abc12345678',
          'title': 'Test video',
          'webpage_url': url.toString(),
          'formats': [
            {'format_id': '18', 'vcodec': 'avc1', 'acodec': 'aac'},
          ],
        });
        var inspections = 0;
        final pending = Completer<ProcessResult>();
        final calls = <List<String>>[];
        final processes = <_TestDownloadProcess>[];
        final engine = YtDlpEngine(
          executablePath: 'yt-dlp',
          reuseYouTubeInspection: true,
          runner: (_) async {
            inspections++;
            return pending.future;
          },
          startProcess: (arguments) async {
            calls.add(arguments);
            final process = _TestDownloadProcess();
            processes.add(process);
            return process;
          },
        );
        final first = engine.fetchMetadata(url);
        final repeat = engine.fetchMetadata(url);

        final job = DownloadJob(
          url: url,
          formatSelector: 'ba/b',
          outputTemplate: '%(title)s.%(ext)s',
        );
        final recording = engine.startDownload(job);
        expect(inspections, 1);
        expect(calls, isEmpty);
        pending.complete(ProcessResult(0, 0, json, ''));
        expect(await repeat, same(await first));
        final session = await recording;
        expect(calls.first, containsAllInOrder(['--load-info-json', '-']));
        expect(calls.first, isNot(contains(url.toString())));
        expect(utf8.decode(processes.first.stdin.bytes), json);
        expect(processes.first.stdin.closed, isTrue);
        await session.progress.drain<void>();
        await session.done;

        final retried = await engine.startDownload(job);
        expect(calls.last.last, url.toString());
        expect(calls.last, isNot(contains('--load-info-json')));
        await retried.progress.drain<void>();
        await retried.done;
      },
    );

    test('explains website access and extraction failures', () async {
      for (final error in {
        'Unsupported URL': 'No public video',
        'No video could be found in this tweet': 'No public video',
        'This video requires authentication': 'sign-in',
        'This video is DRM protected': 'DRM',
        'HTTP Error 403: Forbidden': 'blocked',
      }.entries) {
        final engine = YtDlpEngine(
          executablePath: 'yt-dlp',
          runner: (_) async => ProcessResult(0, 1, '', 'ERROR: ${error.key}'),
        );
        await expectLater(
          engine.fetchMetadata(Uri.parse('https://example.org/post')),
          throwsA(
            isA<EngineException>().having(
              (e) => e.message,
              'message',
              contains(error.value),
            ),
          ),
        );
      }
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

      await engine.fetchMetadata(Uri.parse('https://youtu.be/abc12345678'));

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
