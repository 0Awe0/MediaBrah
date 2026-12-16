import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:mediabrah/core/engine/download_job.dart';
import 'package:mediabrah/core/engine/yt_dlp_engine.dart';

void main() {
  group('YtDlpOutputParser', () {
    test('recognizes YouTube throttling and missing subtitles', () {
      final parser = YtDlpOutputParser();
      parser.parse('[info] There are no subtitles for the requested languages');
      expect(parser.warning, contains('No source subtitles'));
      expect(parser.rateLimited, isFalse);
      parser.parse('ERROR: HTTP Error 429: Too Many Requests');
      expect(parser.rateLimited, isTrue);
    });

    test('parses a downloading progress tick', () {
      final parser = YtDlpOutputParser();
      final progress = parser.parse(
        'MBPROG:${jsonEncode({'status': 'downloading', 'downloaded_bytes': 1024, 'total_bytes': 2048, 'speed': 512.0, 'eta': 2, 'filename': r'C:\media\clip.mp4.part'})}',
      );

      expect(progress, isNotNull);
      expect(progress!.stage, DownloadStage.downloading);
      expect(progress.fraction, 0.5);
      expect(progress.downloadedBytes, 1024);
      expect(progress.totalBytes, 2048);
      expect(progress.speed, 512.0);
      expect(progress.eta, const Duration(seconds: 2));
      expect(progress.filePath, r'C:\media\clip.mp4.part');
    });

    test('falls back to the estimate and computes the fraction', () {
      final parser = YtDlpOutputParser();
      final progress = parser.parse(
        'MBPROG:${jsonEncode({'status': 'downloading', 'downloaded_bytes': 50, 'total_bytes_estimate': 200})}',
      );

      expect(progress!.fraction, 0.25);
      expect(progress.totalBytes, 200);
    });

    test('clamps out-of-range percentages', () {
      final parser = YtDlpOutputParser();
      final progress = parser.parse(
        'MBPROG:${jsonEncode({'status': 'downloading', 'downloaded_bytes': 500, 'total_bytes': 100, '_percent': 500.0})}',
      );

      expect(progress!.fraction, 1.0);
    });

    test('treats yt-dlp percentages as whole-number values', () {
      final parser = YtDlpOutputParser();
      final progress = parser.parse(
        'MBPROG:${jsonEncode({'status': 'downloading', 'downloaded_bytes': 512, 'total_bytes': 1024, '_percent': 50.0})}',
      );

      expect(progress!.fraction, 0.5);
    });

    test('treats finished downloads as processing', () {
      final parser = YtDlpOutputParser();
      final progress = parser.parse(
        'MBPROG:${jsonEncode({'status': 'finished'})}',
      );

      expect(progress!.stage, DownloadStage.processing);
      expect(progress.fraction, 1);
    });

    test('records the final file and completes', () {
      final parser = YtDlpOutputParser();
      final progress = parser.parse(r'MBFILE:C:\media\clip.mp4');

      expect(parser.filePath, r'C:\media\clip.mp4');
      expect(progress!.stage, DownloadStage.completed);
      expect(progress.fraction, 1);
      expect(progress.filePath, r'C:\media\clip.mp4');
    });

    test('marks merge and convert steps as processing', () {
      final parser = YtDlpOutputParser();

      expect(
        parser.parse('[Merger] Merging formats into "clip.mp4"')!.stage,
        DownloadStage.processing,
      );
      expect(
        parser.parse('[ExtractAudio] Destination: clip.mp3')!.stage,
        DownloadStage.processing,
      );
    });

    test('keeps the last engine error and ignores noise', () {
      final parser = YtDlpOutputParser();

      expect(parser.parse(''), isNull);
      expect(parser.parse('[youtube] Extracting URL'), isNull);
      expect(parser.parse('ERROR: first problem'), isNull);
      expect(parser.parse('ERROR: second problem'), isNull);
      expect(parser.errorText, 'ERROR: second problem');
    });

    test('survives malformed JSON', () {
      final parser = YtDlpOutputParser();
      expect(parser.parse('MBPROG:{not json'), isNull);
    });
  });
}
