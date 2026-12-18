/// A start/end section requested through yt-dlp's `--download-sections` flag.
///
/// Android's engine downloads the whole stream first and then applies the same
/// range with FFmpeg, so it needs the values parsed back out of the arguments
/// the download sheet produced for the desktop engine.
class ClipRange {
  const ClipRange({this.start, this.end});

  final Duration? start;
  final Duration? end;

  bool get isEmpty => start == null && end == null;

  /// Length to keep, or null when the clip runs to the end of the media.
  Duration? get duration =>
      end == null ? null : end! - (start ?? Duration.zero);

  @override
  String toString() => 'ClipRange($start, $end)';
}

/// Reads the clip range from a yt-dlp argument list.
ClipRange clipRangeFrom(List<String> arguments) {
  final index = arguments.indexOf('--download-sections');
  if (index == -1) return const ClipRange();
  if (index + 1 >= arguments.length) {
    throw const FormatException('Missing clip range.');
  }
  final range = parseDownloadSections(arguments[index + 1]);
  if (range.isEmpty) {
    throw const FormatException('Enter a valid clip start/end range.');
  }
  return range;
}

/// Parses yt-dlp section syntax such as `*0:30-1:30`, `*30-90` or
/// `*1:00-`. Invalid or empty ranges become an empty [ClipRange].
ClipRange parseDownloadSections(String value) {
  var text = value.trim();
  if (text.startsWith('*')) text = text.substring(1);
  final separator = text.indexOf('-');
  if (separator == -1) return const ClipRange();

  final startText = text.substring(0, separator).trim();
  final endText = text.substring(separator + 1).trim();
  final start = _parseTime(startText);
  final end = _parseTime(endText);
  if (!_isBlank(startText) && start == null) return const ClipRange();
  if (!_isBlank(endText) && end == null) return const ClipRange();
  if (start == null && end == null) return const ClipRange();
  if (end != null && end <= (start ?? Duration.zero)) return const ClipRange();
  return ClipRange(start: start, end: end);
}

/// The language selector for a requested subtitle download, or null when the
/// user did not ask for subtitles. `all` is passed through unchanged.
String? subtitleLanguageSpec(List<String> arguments) {
  final wanted =
      arguments.contains('--write-subs') || arguments.contains('--embed-subs');
  if (!wanted) return null;
  final index = arguments.lastIndexOf('--sub-langs');
  if (index == -1 || index + 1 >= arguments.length) return 'en,en-orig';
  final value = arguments[index + 1].trim();
  return value.isEmpty ? 'en,en-orig' : value;
}

/// True when the user asked for embedded tracks (only possible on Windows).
bool subtitlesEmbedded(List<String> arguments) =>
    arguments.contains('--embed-subs');

Duration? _parseTime(String raw) {
  final text = raw.trim().toLowerCase();
  if (_isBlank(text) || text == 'inf' || text == 'infinity') return null;
  final parts = text.split(':');
  if (parts.length > 3) return null;

  var seconds = 0.0;
  for (final part in parts) {
    final value = double.tryParse(part);
    if (value == null || !value.isFinite || value < 0) return null;
    seconds = seconds * 60 + value;
  }
  if (!seconds.isFinite || seconds > 315360000) return null;
  return Duration(milliseconds: (seconds * 1000).round());
}

bool _isBlank(String value) => value.trim().isEmpty;

/// The selector used by the Smallest video preset.
const smallestVideoSelector = 'wv*+wa/w';

final _videoHeightLimit = RegExp(r'\[height<=(\d+)\]');

/// Reads the height cap from the selectors stored in download presets.
int? videoHeightLimit(String selector) =>
    int.tryParse(_videoHeightLimit.firstMatch(selector)?.group(1) ?? '');

/// Stored presets use a height cap. Apply it to the shorter side in yt-dlp,
/// while leaving custom selectors alone.
String ytDlpVideoSelector(String selector) {
  final limit = videoHeightLimit(selector);
  if (limit == null || selector != 'bv*[height<=$limit]+ba/b[height<=$limit]') {
    return selector;
  }
  final landscape = '[height<=$limit][aspect_ratio>=?1]';
  final portrait = '[width<=$limit][aspect_ratio<1]';
  return 'bv*$landscape+ba/b$landscape/bv*$portrait+ba/b$portrait';
}
