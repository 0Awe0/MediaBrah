import 'subtitle_parser.dart';

/// Serialises subtitle cues back to SRT and slices them for clipped downloads.
abstract final class SubtitleWriter {
  /// Renders [cues] as an SRT document. Empty cues are skipped.
  static String toSrt(Iterable<SubtitleCue> cues) {
    final buffer = StringBuffer();
    var index = 1;
    for (final cue in cues) {
      final text = cue.text.trim();
      if (text.isEmpty) continue;
      final start = cue.start.isNegative ? Duration.zero : cue.start;
      final end = cue.end > start
          ? cue.end
          : start + const Duration(milliseconds: 1);
      buffer
        ..writeln(index++)
        ..writeln('${_timestamp(start)} --> ${_timestamp(end)}')
        ..writeln(text)
        ..writeln();
    }
    return buffer.toString();
  }

  /// Rebases cues to a clip that starts at [start] and drops anything outside
  /// the clip. Cues that straddle an edge are trimmed to it.
  static List<SubtitleCue> shiftAndClip(
    Iterable<SubtitleCue> cues, {
    Duration? start,
    Duration? end,
  }) {
    final from = start ?? Duration.zero;
    if (end != null && end <= from) return const <SubtitleCue>[];

    final result = <SubtitleCue>[];
    for (final cue in cues) {
      if (cue.end <= from) continue;
      if (end != null && cue.start >= end) continue;

      final cueStart = cue.start < from ? Duration.zero : cue.start - from;
      final cueEnd = end != null && cue.end > end ? end - from : cue.end - from;
      final text = cue.text.trim();
      if (text.isEmpty || cueEnd <= cueStart) continue;
      result.add(SubtitleCue(start: cueStart, end: cueEnd, text: text));
    }
    return result;
  }

  static String _timestamp(Duration value) {
    final total = value.inMilliseconds;
    final hours = total ~/ Duration.millisecondsPerHour;
    final minutes =
        (total ~/ Duration.millisecondsPerMinute) % Duration.minutesPerHour;
    final seconds =
        (total ~/ Duration.millisecondsPerSecond) % Duration.secondsPerMinute;
    final millis = total % Duration.millisecondsPerSecond;
    return '${hours.toString().padLeft(2, '0')}:'
        '${minutes.toString().padLeft(2, '0')}:'
        '${seconds.toString().padLeft(2, '0')},'
        '${millis.toString().padLeft(3, '0')}';
  }
}
