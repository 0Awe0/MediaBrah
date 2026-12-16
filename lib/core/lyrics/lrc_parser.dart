import 'package:path/path.dart' as p;

/// Parses a simple .lrc file into timestamped lines.
class LrcLine {
  const LrcLine({required this.time, required this.text});
  final Duration time;
  final String text;
}

class LrcParser {
  static final _timestamp = RegExp(r'\[(\d{1,3}):(\d{2})(?:[.:](\d{1,3}))?\]');

  static List<LrcLine> parse(String content) {
    final lines = <LrcLine>[];
    for (final raw in content.split('\n')) {
      final line = raw.trim();
      final timestamps = <RegExpMatch>[];
      var offset = 0;
      while (offset < line.length) {
        final match = _timestamp.matchAsPrefix(line, offset);
        if (match is! RegExpMatch) break;
        timestamps.add(match);
        offset = match.end;
      }
      // Ignore metadata tags (`[ar:...]`) and untimed text.
      if (timestamps.isEmpty) continue;
      final text = line.substring(offset).trim();
      if (text.isEmpty) continue;
      for (final match in timestamps) {
        final minutes = int.tryParse(match.group(1) ?? '0') ?? 0;
        final seconds = int.tryParse(match.group(2) ?? '0') ?? 0;
        final millisStr = match.group(3);
        final millis = millisStr == null
            ? 0
            : int.parse(millisStr.padRight(3, '0'));
        lines.add(
          LrcLine(
            time: Duration(
              minutes: minutes,
              seconds: seconds,
              milliseconds: millis,
            ),
            text: text,
          ),
        );
      }
    }
    lines.sort((a, b) => a.time.compareTo(b.time));
    return lines;
  }

  /// Finds the .lrc file next to an audio file, if present.
  static String? companionPath(String audioPath) {
    final extension = p.extension(audioPath);
    if (extension.isEmpty || extension.toLowerCase() == '.lrc') return null;
    return '${p.withoutExtension(audioPath)}.lrc';
  }
}
