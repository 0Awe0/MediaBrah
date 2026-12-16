import 'package:flutter_test/flutter_test.dart';
import 'package:mediabrah/core/engine/media_metadata.dart';

const _videoJson = <String, dynamic>{
  'id': 'dQw4w9WgXcQ',
  'title': 'Never Gonna Give You Up',
  'uploader': 'Rick Astley',
  'channel': 'Rick Astley',
  'description': 'The classic.',
  'duration': 213.0,
  'thumbnail': 'https://i.ytimg.com/vi/dQw4w9WgXcQ/maxresdefault.jpg',
  'webpage_url': 'https://www.youtube.com/watch?v=dQw4w9WgXcQ',
  'view_count': 1500000000,
  'is_live': false,
  'formats': <Map<String, dynamic>>[
    {
      'format_id': '140',
      'ext': 'm4a',
      'acodec': 'mp4a.40.2',
      'vcodec': 'none',
      'abr': 129.5,
      'asr': 44100,
      'filesize': 3456789,
      'tbr': 129.5,
    },
    {
      'format_id': '137',
      'ext': 'mp4',
      'vcodec': 'avc1.640028',
      'acodec': 'none',
      'height': 1080,
      'fps': 30,
      'tbr': 4000,
      'filesize': 100000000,
    },
    {
      'format_id': '22',
      'ext': 'mp4',
      'vcodec': 'avc1.64001F',
      'acodec': 'mp4a.40.2',
      'height': 720,
      'fps': 30,
      'tbr': 1500,
      'filesize_approx': 50000000,
    },
    {
      'format_id': '18',
      'ext': 'mp4',
      'vcodec': 'avc1.42001E',
      'acodec': 'mp4a.40.2',
      'height': 360,
      'fps': 30,
      'tbr': 500,
    },
  ],
  'subtitles': <String, dynamic>{'en': <dynamic>[], 'es': <dynamic>[]},
  'automatic_captions': <String, dynamic>{'en': <dynamic>[], 'de': <dynamic>[]},
};

void main() {
  group('MediaMetadata.fromJson', () {
    test('reads a single video', () {
      final metadata = MediaMetadata.fromJson(_videoJson);

      expect(metadata.id, 'dQw4w9WgXcQ');
      expect(metadata.title, 'Never Gonna Give You Up');
      expect(metadata.channelLabel, 'Rick Astley');
      expect(metadata.duration, const Duration(seconds: 213));
      expect(metadata.isLive, isFalse);
      expect(metadata.viewCount, 1500000000);
      expect(metadata.isPlaylist, isFalse);
      expect(metadata.webpageUrl.toString(), contains('dQw4w9WgXcQ'));
      expect(metadata.subtitleLanguages, {'en', 'es'});
      expect(metadata.automaticCaptionLanguages, {'en', 'de'});
    });

    test('splits video and audio formats best-first', () {
      final metadata = MediaMetadata.fromJson(_videoJson);

      expect(metadata.videoFormats.map((format) => format.height), [
        1080,
        720,
        360,
      ]);
      expect(metadata.audioFormats, hasLength(1));
      expect(metadata.audioFormats.single.qualityLabel, '130 kbps');
      expect(metadata.videoFormats.first.qualityLabel, '1080p');
      expect(metadata.videoFormats.first.sizeLabel, '95.4 MB');
      expect(metadata.videoFormats.first.hasAudio, isFalse);
      expect(metadata.videoFormats[1].hasAudio, isTrue);
    });

    test('reads playlists and their entries', () {
      final metadata = MediaMetadata.fromJson({
        '_type': 'playlist',
        'id': 'PL123',
        'title': 'Late night mixtape',
        'webpage_url': 'https://www.youtube.com/playlist?list=PL123',
        'entries': <Map<String, dynamic>>[
          {'id': 'one', 'title': 'First tape', 'duration': 60},
          {'id': 'two', 'title': 'Second tape'},
        ],
      });

      expect(metadata.isPlaylist, isTrue);
      expect(metadata.entries, hasLength(2));
      expect(metadata.entries.first.title, 'First tape');
      expect(metadata.entries.first.duration, const Duration(minutes: 1));
    });

    test('falls back to safe defaults for sparse JSON', () {
      final metadata = MediaMetadata.fromJson(
        const <String, dynamic>{},
        fallbackUrl: Uri.parse('https://www.youtube.com/watch?v=abc12345678'),
      );

      expect(metadata.id, 'abc12345678');
      expect(metadata.title, 'Untitled tape');
      expect(metadata.channelLabel, 'Unknown channel');
      expect(metadata.duration, isNull);
      expect(metadata.formats, isEmpty);
      expect(metadata.subtitleLanguages, isEmpty);
    });

    test('marks live streams', () {
      final metadata = MediaMetadata.fromJson({..._videoJson, 'is_live': true});
      expect(metadata.isLive, isTrue);
    });

    test('keeps separate codecs at the same resolution', () {
      final metadata = MediaMetadata.fromJson({
        'formats': [
          {
            'format_id': 'a',
            'ext': 'mp4',
            'vcodec': 'avc1.640028',
            'acodec': 'none',
            'height': 1080,
          },
          {
            'format_id': 'b',
            'ext': 'mp4',
            'vcodec': 'vp9',
            'acodec': 'none',
            'height': 1080,
          },
        ],
      });

      expect(metadata.videoFormats, hasLength(2));
    });

    test('reads video ids from short and shorts links', () {
      final short = MediaMetadata.fromJson(
        const <String, dynamic>{},
        fallbackUrl: Uri.parse('https://youtu.be/abc12345678'),
      );
      final shorts = MediaMetadata.fromJson(
        const <String, dynamic>{},
        fallbackUrl: Uri.parse('https://www.youtube.com/shorts/xyz98765432'),
      );

      expect(short.id, 'abc12345678');
      expect(shorts.id, 'xyz98765432');
    });
  });

  group('MediaFormat', () {
    test('labels audio-only streams by bitrate', () {
      final format = MediaFormat.fromJson({
        'format_id': '251',
        'ext': 'webm',
        'vcodec': 'none',
        'acodec': 'opus',
        'abr': 160.0,
      });

      expect(format.isAudioOnly, isTrue);
      expect(format.qualityLabel, '160 kbps');
      expect(format.sizeLabel, '—');
    });
  });
}
