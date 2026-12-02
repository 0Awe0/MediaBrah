import 'package:flutter_test/flutter_test.dart';
import 'package:mediabrah/core/subtitles/subtitle_parser.dart';

void main() {
  const srt = '''
1
00:00:01,000 --> 00:00:03,500
Hello <i>brah</i>

2
00:00:04,000 --> 00:00:06,000
Second line
on two rows
''';

  const vtt = '''WEBVTT

00:01.000 --> 00:03.000 align:start
First cue

00:04.500 --> 00:06.000
Second cue
''';

  test('parses SRT cues and strips tags', () {
    final cues = SubtitleParser.parse(srt);

    expect(cues, hasLength(2));
    expect(cues.first.start, const Duration(seconds: 1));
    expect(cues.first.end, const Duration(milliseconds: 3500));
    expect(cues.first.text, 'Hello brah');
    expect(cues[1].text, 'Second line\non two rows');
  });

  test('parses WebVTT short timestamps and cue settings', () {
    final cues = SubtitleParser.parse(vtt);

    expect(cues, hasLength(2));
    expect(cues.first.start, const Duration(seconds: 1));
    expect(cues.first.end, const Duration(seconds: 3));
    expect(cues.last.start, const Duration(milliseconds: 4500));
  });

  test('finds the cue for a position', () {
    final cues = SubtitleParser.parse(srt);
    expect(cues.first.contains(const Duration(seconds: 2)), isTrue);
    expect(cues.first.contains(const Duration(seconds: 4)), isFalse);
  });

  test('ignores malformed and empty content', () {
    expect(SubtitleParser.parse(''), isEmpty);
    expect(SubtitleParser.parse('not a subtitle'), isEmpty);
  });
}
