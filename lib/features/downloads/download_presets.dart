import 'package:material_ui/material_ui.dart';

/// Whether a tape is saved as video or audio.
enum DownloadKind { video, audio }

/// A download choice shown as a chip in the downloader sheet. Each preset maps
/// to a yt-dlp format expression plus optional conversion flags.
@immutable
class DownloadPreset {
  const DownloadPreset({
    required this.id,
    required this.label,
    required this.subtitle,
    required this.kind,
    required this.formatSelector,
    this.extraArguments = const <String>[],
  });

  final String id;
  final String label;
  final String subtitle;
  final DownloadKind kind;

  /// yt-dlp `-f` expression.
  final String formatSelector;

  /// Extra flags such as audio extraction or container preference.
  final List<String> extraArguments;

  bool get isAudio => kind == DownloadKind.audio;

  static const DownloadPreset videoBest = DownloadPreset(
    id: 'video.best',
    label: 'Best',
    subtitle: 'Highest resolution available',
    kind: DownloadKind.video,
    formatSelector: 'bv*+ba/b',
    extraArguments: [
      '--merge-output-format',
      'mp4/mkv',
      '--embed-metadata',
      '--embed-thumbnail',
    ],
  );

  static const DownloadPreset video1080 = DownloadPreset(
    id: 'video.1080',
    label: '1080p',
    subtitle: 'Full HD, good balance',
    kind: DownloadKind.video,
    formatSelector: 'bv*[height<=1080]+ba/b[height<=1080]/b',
    extraArguments: [
      '--merge-output-format',
      'mp4/mkv',
      '--embed-metadata',
      '--embed-thumbnail',
    ],
  );

  static const DownloadPreset video720 = DownloadPreset(
    id: 'video.720',
    label: '720p',
    subtitle: 'HD, smaller file',
    kind: DownloadKind.video,
    formatSelector: 'bv*[height<=720]+ba/b[height<=720]/b',
    extraArguments: [
      '--merge-output-format',
      'mp4/mkv',
      '--embed-metadata',
      '--embed-thumbnail',
    ],
  );

  static const DownloadPreset video480 = DownloadPreset(
    id: 'video.480',
    label: '480p',
    subtitle: 'SD, easy on storage',
    kind: DownloadKind.video,
    formatSelector: 'bv*[height<=480]+ba/b[height<=480]/b',
    extraArguments: [
      '--merge-output-format',
      'mp4/mkv',
      '--embed-metadata',
      '--embed-thumbnail',
    ],
  );

  static const DownloadPreset audioMp3 = DownloadPreset(
    id: 'audio.mp3',
    label: 'MP3 320',
    subtitle: 'Plays anywhere',
    kind: DownloadKind.audio,
    formatSelector: 'ba/b',
    extraArguments: [
      '--extract-audio',
      '--audio-format',
      'mp3',
      '--audio-quality',
      '320K',
      '--embed-metadata',
      '--embed-thumbnail',
    ],
  );

  static const DownloadPreset audioM4a = DownloadPreset(
    id: 'audio.m4a',
    label: 'M4A',
    subtitle: 'Best audio, small file',
    kind: DownloadKind.audio,
    formatSelector: 'ba/b',
    extraArguments: [
      '--extract-audio',
      '--audio-format',
      'm4a',
      '--audio-quality',
      '0',
      '--embed-metadata',
      '--embed-thumbnail',
    ],
  );

  static const DownloadPreset audioOriginal = DownloadPreset(
    id: 'audio.original',
    label: 'Original',
    subtitle: 'No re-encode',
    kind: DownloadKind.audio,
    formatSelector: 'ba/b',
    extraArguments: ['--embed-metadata', '--embed-thumbnail'],
  );

  static const List<DownloadPreset> all = [
    videoBest,
    video1080,
    video720,
    video480,
    audioMp3,
    audioM4a,
    audioOriginal,
  ];

  static const List<DownloadPreset> videoPresets = [
    videoBest,
    video1080,
    video720,
    video480,
  ];

  static const List<DownloadPreset> audioPresets = [
    audioMp3,
    audioM4a,
    audioOriginal,
  ];

  /// Falls back to the best matching preset for unknown ids (stored jobs from
  /// older versions, for example).
  static DownloadPreset byId(String id) {
    return all.firstWhere((preset) => preset.id == id, orElse: () => videoBest);
  }

  @override
  String toString() => 'DownloadPreset($id)';
}
