import 'package:flutter_test/flutter_test.dart';
import 'package:mediabrah/core/engine/download_extras.dart';

void main() {
  group('clip ranges', () {
    test('parses colon timestamps', () {
      final range = parseDownloadSections('*0:30-1:30');

      expect(range.start, const Duration(seconds: 30));
      expect(range.end, const Duration(seconds: 90));
      expect(range.duration, const Duration(seconds: 60));
    });

    test('parses plain seconds and an open end', () {
      final range = parseDownloadSections('*45-');

      expect(range.start, const Duration(seconds: 45));
      expect(range.end, isNull);
      expect(range.duration, isNull);
    });

    test('reads the range out of job arguments', () {
      final range = clipRangeFrom(const [
        '--embed-subs',
        '--download-sections',
        '*1:00-2:00',
        '--force-keyframes-at-cuts',
      ]);

      expect(range.start, const Duration(minutes: 1));
      expect(range.end, const Duration(minutes: 2));
    });

    test('ignores invalid and empty sections', () {
      expect(parseDownloadSections('*NaN-10').isEmpty, isTrue);
      expect(parseDownloadSections('*1e999-').isEmpty, isTrue);
      expect(parseDownloadSections('*-0').isEmpty, isTrue);
      expect(
        () => clipRangeFrom(const ['--download-sections', '*bad-10']),
        throwsFormatException,
      );
      expect(parseDownloadSections('*2:00-1:00').isEmpty, isTrue);
      expect(parseDownloadSections('*nope-1:00').isEmpty, isTrue);
      expect(parseDownloadSections('*').isEmpty, isTrue);
      expect(clipRangeFrom(const ['--embed-subs']).isEmpty, isTrue);
    });
  });

  group('subtitle arguments', () {
    test('detects sidecar and embedded requests', () {
      expect(
        subtitleLanguageSpec(const [
          '--write-subs',
          '--sub-langs',
          'en,en-orig',
        ]),
        'en,en-orig',
      );
      expect(
        subtitleLanguageSpec(const ['--embed-subs', '--sub-langs', 'all']),
        'all',
      );
      expect(subtitleLanguageSpec(const ['--audio-format', 'mp3']), isNull);
    });

    test('defaults to English when no language is given', () {
      expect(subtitleLanguageSpec(const ['--write-subs']), 'en,en-orig');
    });

    test('reports embedded requests separately', () {
      expect(subtitlesEmbedded(const ['--embed-subs']), isTrue);
      expect(subtitlesEmbedded(const ['--write-subs']), isFalse);
    });
  });
}
