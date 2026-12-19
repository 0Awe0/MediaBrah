import 'package:flutter_test/flutter_test.dart';
import 'package:mediabrah/core/engine/download_extras.dart';
import 'package:mediabrah/core/engine/media_metadata.dart';
import 'package:mediabrah/features/downloads/download_presets.dart';

void main() {
  test('preset ids are unique and resolvable', () {
    final ids = DownloadPreset.all.map((preset) => preset.id).toList();
    expect(ids.toSet(), hasLength(ids.length));
    for (final id in ids) {
      expect(DownloadPreset.byId(id).id, id);
    }
    expect(DownloadPreset.byId('gone').id, DownloadPreset.videoBest.id);
  });

  test('video presets cover the requested resolutions plus smallest', () {
    final labels = DownloadPreset.videoPresets.map((p) => p.label).toSet();
    expect(
      labels,
      containsAll(['144p', '240p', '360p', '480p', '720p', '1080p']),
    );
    expect(labels, containsAll(['1440p', '4K', '8K', 'Smallest']));
    expect(DownloadPreset.videoPresets.every((p) => !p.isAudio), isTrue);
  });

  test('X streams with unspecified codecs still offer video qualities', () {
    final post = MediaMetadata.fromJson({
      'formats': [
        {
          'ext': 'mp4',
          'url': 'https://example.org/audio.m3u8',
          'vcodec': 'none',
        },
        {
          'ext': 'mp4',
          'url': 'https://example.org/video.m3u8',
          'vcodec': 'avc1',
          'acodec': 'none',
          'width': 720,
          'height': 900,
        },
        {
          'ext': 'mp4',
          'url': 'https://example.org/combined.mp4',
          'width': 480,
          'height': 600,
        },
      ],
    });
    expect(post.formats.first.isAudioOnly, isTrue);
    expect(post.formats[1].hasAudio, isFalse);
    expect(DownloadPreset.videoPresetsFor([post]), [
      DownloadPreset.videoBest,
      DownloadPreset.video720,
      DownloadPreset.video480,
      DownloadPreset.videoSmallest,
    ]);
  });

  test('video choices offer resolutions shared by the selected entries', () {
    MediaMetadata source(List<int> heights, {bool hasAudio = true}) =>
        MediaMetadata(
          id: 'source',
          title: 'Tape',
          formats: [
            for (final height in heights)
              MediaFormat(
                formatId: '$height',
                ext: 'mp4',
                videoCodec: 'avc1',
                height: height,
              ),
            if (hasAudio)
              const MediaFormat(
                formatId: 'audio',
                ext: 'm4a',
                audioCodec: 'aac',
              ),
          ],
        );

    expect(
      DownloadPreset.videoPresetsFor([
        source([144, 360, 360]),
      ]),
      [
        DownloadPreset.videoBest,
        DownloadPreset.video360,
        DownloadPreset.video144,
        DownloadPreset.videoSmallest,
      ],
    );
    expect(
      DownloadPreset.videoPresetsFor([
        source([144, 360]),
        source([360, 480]),
      ]),
      [
        DownloadPreset.videoBest,
        DownloadPreset.video360,
        DownloadPreset.videoSmallest,
      ],
    );
    expect(
      DownloadPreset.videoPresetsFor([
        source([360]),
        source([]),
      ]),
      [DownloadPreset.videoBest, DownloadPreset.videoSmallest],
    );
    expect(
      DownloadPreset.videoPresetsFor([
        source([360], hasAudio: false),
      ]),
      [DownloadPreset.videoBest, DownloadPreset.videoSmallest],
    );
  });

  test('audio presets cover the requested formats and bitrates', () {
    final formats = {
      for (final preset in DownloadPreset.audioPresets)
        if (preset.audioFormat != null) preset.audioFormat!,
    };
    expect(formats, containsAll(['mp3', 'm4a', 'aac', 'opus', 'wav', 'flac']));
    expect(
      DownloadPreset.audioPresets
          .where((p) => p.supportsBitrate)
          .map((p) => p.id),
      containsAll(['audio.mp3', 'audio.m4a', 'audio.aac', 'audio.opus']),
    );
    expect(DownloadPreset.audioFlac.supportsBitrate, isFalse);
    expect(DownloadPreset.audioOriginal.audioFormat, isNull);
  });

  test('portrait and nonstandard resolutions are offered and restored', () {
    const source = MediaMetadata(
      id: 'portrait',
      title: 'Portrait tape',
      formats: [
        MediaFormat(
          formatId: 'hd',
          ext: 'mp4',
          width: 720,
          height: 1280,
          audioCodec: 'aac',
          videoCodec: 'avc1',
        ),
        MediaFormat(
          formatId: 'short',
          ext: 'mp4',
          width: 576,
          height: 1024,
          audioCodec: 'aac',
          videoCodec: 'avc1',
        ),
      ],
    );

    final presets = DownloadPreset.videoPresetsFor([source]);
    expect(presets.map((preset) => preset.label), [
      'Best',
      '720p',
      '576p',
      'Smallest',
    ]);
    final restored = DownloadPreset.byId(presets[2].id);
    expect(restored.formatSelector, presets[2].formatSelector);
    final selector = ytDlpVideoSelector(restored.formatSelector);
    expect(selector, contains('[height<=576][aspect_ratio>=?1]'));
    expect(selector, contains('[width<=576][aspect_ratio<1]'));
  });
}
