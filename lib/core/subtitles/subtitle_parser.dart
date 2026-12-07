/// A single timed subtitle line.
class SubtitleCue {
  const SubtitleCue({
    required this.start,
    required this.end,
    required this.text,
  });

  final Duration start;
  final Duration end;
  final String text;

  bool contains(Duration position) => position >= start && position <= end;
}

/// Parses SRT and WebVTT files into cues. Tags and cue settings are stripped
/// so the player can render plain text.
abstract final class SubtitleParser {
  static final RegExp _tag = RegExp(r'<[^>]*>');

  static List<SubtitleCue> parse(String content) {
    final normalized = content
        .replaceAll('\r\n', '\n')
        .replaceAll('\r', '\n')
        .trim();
    if (normalized.isEmpty) return const <SubtitleCue>[];

    final cues = <SubtitleCue>[];
    for (final block in normalized.split(RegExp(r'\n\s*\n'))) {
      final lines = block.split('\n');
      final timingIndex = lines.indexWhere((line) => line.contains('-->'));
      if (timingIndex < 0) continue;

      final times = lines[timingIndex].split('-->');
      if (times.length != 2) continue;

      final start = _parseTime(times[0]);
      final end = _parseTime(times[1]);
      if (start == null || end == null || end < start) continue;

      final text = lines
          .skip(timingIndex + 1)
          .map((line) => line.replaceAll(_tag, '').trim())
          .where((line) => line.isNotEmpty)
          .join('\n');
      if (text.isEmpty) continue;

      cues.add(SubtitleCue(start: start, end: end, text: text));
    }

    cues.sort((a, b) => a.start.compareTo(b.start));
    return cues;
  }

  static Duration? _parseTime(String raw) {
    // Drop cue settings after the timestamp ("00:00:01.000 align:start").
    final value = raw.trim().split(RegExp(r'\s+')).first;
    final parts = value.replaceAll(',', '.').split(':');
    if (parts.length < 2 || parts.length > 3) return null;

    final secondsPart = double.tryParse(parts.last);
    if (secondsPart == null ||
        !secondsPart.isFinite ||
        secondsPart < 0 ||
        secondsPart >= 60) {
      return null;
    }
    final minutes = int.tryParse(parts[parts.length - 2]);
    if (minutes == null || minutes < 0) return null;
    final hours = parts.length == 3 ? int.tryParse(parts.first) : 0;
    if (hours == null || hours < 0) return null;

    return Duration(
      hours: hours,
      minutes: minutes,
      milliseconds: (secondsPart * 1000).round(),
    );
  }
}
