import 'package:flutter_test/flutter_test.dart';
import 'package:mediabrah/core/subtitles/subtitle_parser.dart';
import 'package:mediabrah/core/subtitles/subtitle_writer.dart';

void main() {
  test('writes cues as SRT with millisecond timestamps', () {
    final srt = SubtitleWriter.toSrt(const [
      SubtitleCue(
        start: Duration(milliseconds: 1500),
        end: Duration(seconds: 3),
        text: 'Hello',
      ),
      SubtitleCue(
        start: Duration(hours: 1, minutes: 2, seconds: 3),
        end: Duration(hours: 1, minutes: 2, seconds: 4),
        text: 'Later',
      ),
    ]);

    expect(srt, contains('00:00:01,500 --> 00:00:03,000'));
    expect(srt, contains('01:02:03,000 --> 01:02:04,000'));
    expect(srt, contains('Hello'));
    expect(srt, contains('Later'));
  });

  test('shifts and clips cues to the selected section', () {
    final cues = SubtitleWriter.shiftAndClip(
      const [
        SubtitleCue(
          start: Duration(seconds: 5),
          end: Duration(seconds: 8),
          text: 'Before',
        ),
        SubtitleCue(
          start: Duration(seconds: 8),
          end: Duration(seconds: 16),
          text: 'Straddles the start',
        ),
        SubtitleCue(
          start: Duration(seconds: 20),
          end: Duration(seconds: 24),
          text: 'Inside',
        ),
        SubtitleCue(
          start: Duration(seconds: 28),
          end: Duration(seconds: 32),
          text: 'Straddles the end',
        ),
        SubtitleCue(
          start: Duration(seconds: 40),
          end: Duration(seconds: 44),
          text: 'After',
        ),
      ],
      start: const Duration(seconds: 10),
      end: const Duration(seconds: 30),
    );

    expect(cues, hasLength(3));
    expect(cues[0].start, Duration.zero);
    expect(cues[0].end, const Duration(seconds: 6));
    expect(cues[0].text, 'Straddles the start');
    expect(cues[1].start, const Duration(seconds: 10));
    expect(cues[1].end, const Duration(seconds: 14));
    expect(cues[2].start, const Duration(seconds: 18));
    expect(cues[2].end, const Duration(seconds: 20));
    expect(cues[2].text, 'Straddles the end');
  });

  test('keeps cues when no section is requested', () {
    final cues = SubtitleWriter.shiftAndClip(const [
      SubtitleCue(
        start: Duration(seconds: 1),
        end: Duration(seconds: 2),
        text: 'One',
      ),
    ]);

    expect(cues.single.start, const Duration(seconds: 1));
    expect(cues.single.end, const Duration(seconds: 2));
  });
}
