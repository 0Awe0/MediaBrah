import 'package:material_ui/material_ui.dart';

import '../../core/engine/download_extras.dart';
import '../../core/engine/media_metadata.dart';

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

  /// The audio container this preset asks yt-dlp to produce, or null when the
  /// source stream is kept as-is.
  String? get audioFormat {
    final index = extraArguments.indexOf('--audio-format');
    if (index == -1 || index + 1 >= extraArguments.length) return null;
    final value = extraArguments[index + 1].toLowerCase();
    return value.isEmpty ? null : value;
  }

  /// Lossy formats can be asked for a specific bitrate. Lossless/original
  /// formats ignore the bitrate chips.
  bool get supportsBitrate =>
      const {'mp3', 'm4a', 'aac', 'opus'}.contains(audioFormat);

  /// Default bitrate shown when the user has not picked one.
  int? get defaultBitrate => switch (audioFormat) {
    'mp3' => 320,
    'm4a' || 'aac' || 'opus' => 192,
    _ => null,
  };

  static const List<String> _videoExtras = [
    '--embed-metadata',
    '--embed-thumbnail',
  ];

  static const List<String> _audioExtras = [
    '--extract-audio',
    '--embed-metadata',
    '--embed-thumbnail',
  ];

  static const DownloadPreset videoBest = DownloadPreset(
    id: 'video.best',
    label: 'Best',
    subtitle: 'Highest resolution available',
    kind: DownloadKind.video,
    formatSelector: 'bv*+ba/b',
    extraArguments: _videoExtras,
  );

  static const DownloadPreset video2160 = DownloadPreset(
    id: 'video.2160',
    label: '4K',
    subtitle: 'Ultra HD, biggest file',
    kind: DownloadKind.video,
    formatSelector: 'bv*[height<=2160]+ba/b[height<=2160]',
    extraArguments: _videoExtras,
  );

  static const DownloadPreset video4320 = DownloadPreset(
    id: 'video.4320',
    label: '8K',
    subtitle: '4320p, very large file',
    kind: DownloadKind.video,
    formatSelector: 'bv*[height<=4320]+ba/b[height<=4320]',
    extraArguments: _videoExtras,
  );

  static const DownloadPreset video1440 = DownloadPreset(
    id: 'video.1440',
    label: '1440p',
    subtitle: 'Quad HD, crisp detail',
    kind: DownloadKind.video,
    formatSelector: 'bv*[height<=1440]+ba/b[height<=1440]',
    extraArguments: _videoExtras,
  );

  static const DownloadPreset video1080 = DownloadPreset(
    id: 'video.1080',
    label: '1080p',
    subtitle: 'Full HD, good balance',
    kind: DownloadKind.video,
    formatSelector: 'bv*[height<=1080]+ba/b[height<=1080]',
    extraArguments: _videoExtras,
  );

  static const DownloadPreset video720 = DownloadPreset(
    id: 'video.720',
    label: '720p',
    subtitle: 'HD, smaller file',
    kind: DownloadKind.video,
    formatSelector: 'bv*[height<=720]+ba/b[height<=720]',
    extraArguments: _videoExtras,
  );

  static const DownloadPreset video480 = DownloadPreset(
    id: 'video.480',
    label: '480p',
    subtitle: 'SD, easy on storage',
    kind: DownloadKind.video,
    formatSelector: 'bv*[height<=480]+ba/b[height<=480]',
    extraArguments: _videoExtras,
  );

  static const DownloadPreset video360 = DownloadPreset(
    id: 'video.360',
    label: '360p',
    subtitle: 'Small and quick',
    kind: DownloadKind.video,
    formatSelector: 'bv*[height<=360]+ba/b[height<=360]',
    extraArguments: _videoExtras,
  );

  static const DownloadPreset video144 = DownloadPreset(
    id: 'video.144',
    label: '144p',
    subtitle: 'Tiny file for slow links',
    kind: DownloadKind.video,
    formatSelector: 'bv*[height<=144]+ba/b[height<=144]',
    extraArguments: _videoExtras,
  );

  static const DownloadPreset video240 = DownloadPreset(
    id: 'video.240',
    label: '240p',
    subtitle: 'Low resolution, saves data',
    kind: DownloadKind.video,
    formatSelector: 'bv*[height<=240]+ba/b[height<=240]',
    extraArguments: _videoExtras,
  );

  static const DownloadPreset videoSmallest = DownloadPreset(
    id: 'video.smallest',
    label: 'Smallest',
    subtitle: 'Lowest quality the source offers',
    kind: DownloadKind.video,
    formatSelector: smallestVideoSelector,
    extraArguments: _videoExtras,
  );

  static const DownloadPreset audioMp3 = DownloadPreset(
    id: 'audio.mp3',
    label: 'MP3',
    subtitle: 'Plays anywhere',
    kind: DownloadKind.audio,
    formatSelector: 'ba/b',
    extraArguments: [
      ..._audioExtras,
      '--audio-format',
      'mp3',
      '--audio-quality',
      '320K',
    ],
  );

  static const DownloadPreset audioM4a = DownloadPreset(
    id: 'audio.m4a',
    label: 'M4A',
    subtitle: 'AAC in an Apple-friendly container',
    kind: DownloadKind.audio,
    formatSelector: 'ba/b',
    extraArguments: [
      ..._audioExtras,
      '--audio-format',
      'm4a',
      '--audio-quality',
      '192K',
    ],
  );

  static const DownloadPreset audioAac = DownloadPreset(
    id: 'audio.aac',
    label: 'AAC',
    subtitle: 'Efficient, widely supported',
    kind: DownloadKind.audio,
    formatSelector: 'ba/b',
    extraArguments: [
      ..._audioExtras,
      '--audio-format',
      'aac',
      '--audio-quality',
      '192K',
    ],
  );

  static const DownloadPreset audioOpus = DownloadPreset(
    id: 'audio.opus',
    label: 'OPUS',
    subtitle: 'Great quality at low bitrates',
    kind: DownloadKind.audio,
    formatSelector: 'ba/b',
    extraArguments: [
      ..._audioExtras,
      '--audio-format',
      'opus',
      '--audio-quality',
      '192K',
    ],
  );

  static const DownloadPreset audioWav = DownloadPreset(
    id: 'audio.wav',
    label: 'WAV',
    subtitle: 'Uncompressed, editing-friendly',
    kind: DownloadKind.audio,
    formatSelector: 'ba/b',
    extraArguments: [..._audioExtras, '--audio-format', 'wav'],
  );

  static const DownloadPreset audioFlac = DownloadPreset(
    id: 'audio.flac',
    label: 'FLAC',
    subtitle: 'Lossless archive copy',
    kind: DownloadKind.audio,
    formatSelector: 'ba/b',
    extraArguments: [..._audioExtras, '--audio-format', 'flac'],
  );

  static const DownloadPreset audioOriginal = DownloadPreset(
    id: 'audio.original',
    label: 'Original',
    subtitle: 'No re-encode',
    kind: DownloadKind.audio,
    formatSelector: 'ba/b',
    extraArguments: ['--embed-metadata', '--embed-thumbnail'],
  );

  static const List<DownloadPreset> all = [...videoPresets, ...audioPresets];

  static const List<DownloadPreset> videoPresets = [
    videoBest,
    video4320,
    video2160,
    video1440,
    video1080,
    video720,
    video480,
    video360,
    video240,
    video144,
    videoSmallest,
  ];

  static const List<DownloadPreset> audioPresets = [
    audioMp3,
    audioM4a,
    audioAac,
    audioOpus,
    audioWav,
    audioFlac,
    audioOriginal,
  ];

  /// Fixed resolution choices must be available on every selected tape.
  /// Unknown resolutions still allow Best and Smallest.
  static List<DownloadPreset> videoPresetsFor(Iterable<MediaMetadata> sources) {
    Set<int>? available;
    for (final source in sources) {
      final hasSeparateAudio = source.formats.any(
        (format) => format.isAudioOnly,
      );
      final resolutions = <int>{
        for (final format in source.formats)
          if (format.resolution case final int resolution
              when format.hasVideo && (format.hasAudio || hasSeparateAudio))
            resolution,
      };
      available = available?.intersection(resolutions) ?? resolutions;
      if (available.isEmpty) break;
    }
    final resolutions = available?.toList() ?? <int>[];
    resolutions.sort((a, b) => b.compareTo(a));
    return [
      videoBest,
      for (final resolution in resolutions) byId('video.$resolution'),
      videoSmallest,
    ];
  }

  static final _resolutionId = RegExp(r'^video\.([1-9][0-9]*)$');

  /// Falls back to the best matching preset for unknown ids (stored jobs from
  /// older versions, for example).
  static DownloadPreset byId(String id) {
    final known = all.where((preset) => preset.id == id).firstOrNull;
    if (known != null) return known;
    final resolution = int.tryParse(
      _resolutionId.firstMatch(id)?.group(1) ?? '',
    );
    if (resolution == null) return videoBest;
    return DownloadPreset(
      id: id,
      label: '${resolution}p',
      subtitle: 'Up to ${resolution}p',
      kind: DownloadKind.video,
      formatSelector: 'bv*[height<=$resolution]+ba/b[height<=$resolution]',
      extraArguments: _videoExtras,
    );
  }

  @override
  String toString() => 'DownloadPreset($id)';
}
