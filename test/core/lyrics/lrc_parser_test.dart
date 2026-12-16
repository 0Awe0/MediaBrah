import 'package:flutter_test/flutter_test.dart';
import 'package:mediabrah/core/lyrics/lrc_parser.dart';

void main() {
  test('parses lrc lines', () {
    const content = '''
[00:12.00] First line
[00:34.500] Second line
[01:00.00] Third
''';
    final lines = LrcParser.parse(content);
    expect(lines.length, 3);
    expect(lines[0].text, 'First line');
    expect(lines[1].time, const Duration(seconds: 34, milliseconds: 500));
    expect(lines[2].time, const Duration(minutes: 1));
  });

  test('a line with several leading timestamps repeats the text', () {
    const content = '''
[00:10.00][01:05.50]Chorus line
[ar:Artist]
[00:50.250]Bridge
''';
    final lines = LrcParser.parse(content);
    expect(lines.map((line) => line.text), [
      'Chorus line',
      'Bridge',
      'Chorus line',
    ]);
    expect(lines.map((line) => line.time), [
      const Duration(seconds: 10),
      const Duration(seconds: 50, milliseconds: 250),
      const Duration(minutes: 1, seconds: 5, milliseconds: 500),
    ]);
  });

  test('companion path swaps extension', () {
    expect(LrcParser.companionPath('/music/song.mp3'), '/music/song.lrc');
  });
}
