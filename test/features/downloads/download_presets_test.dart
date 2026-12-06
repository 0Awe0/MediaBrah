import 'package:flutter_test/flutter_test.dart';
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
}
