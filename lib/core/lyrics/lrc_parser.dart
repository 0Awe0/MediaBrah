import 'package:path/path.dart' as p;

/// Parses a simple .lrc file into timestamped lines.
class LrcLine {
  const LrcLine({required this.time, required this.text});
  final Duration time;
  final String text;
}

class LrcParser {
  static List<LrcLine> parse(String content) {
    final lines = <LrcLine>[];
    final regex = RegExp(r'\[(\d{1,2}):(\d{2})(?:\.(\d{1,3}))?\](.*)');
    for (final raw in content.split('\n')) {
      final match = regex.firstMatch(raw.trim());
      if (match == null) continue;
      final minutes = int.tryParse(match.group(1) ?? '0') ?? 0;
      final seconds = int.tryParse(match.group(2) ?? '0') ?? 0;
      final millisStr = match.group(3);
      final millis = millisStr == null
          ? 0
          : int.parse(millisStr.padRight(3, '0'));
      final text = match.group(4)?.trim() ?? '';
      if (text.isEmpty) continue;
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
