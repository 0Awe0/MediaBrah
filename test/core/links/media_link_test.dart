import 'package:flutter_test/flutter_test.dart';
import 'package:mediabrah/core/links/media_link.dart';

void main() {
  group('YouTube', () {
    test('short youtu.be link loses tracking params', () {
      final link = MediaLinkParser.parse(
        'https://youtu.be/dQw4w9WgXcQ?si=tracking',
      );

      expect(link.source, MediaSource.youtube);
      expect(link.videoId, 'dQw4w9WgXcQ');
      expect(
        link.uri.toString(),
        'https://www.youtube.com/watch?v=dQw4w9WgXcQ',
      );
      expect(link.isPlaylist, isFalse);
    });

    test('watch link keeps playlist and start time', () {
      final link = MediaLinkParser.parse(
        'https://www.youtube.com/watch?v=dQw4w9WgXcQ&list=PL123&t=90&feature=share',
      );

      expect(link.videoId, 'dQw4w9WgXcQ');
      expect(link.playlistId, 'PL123');
      expect(link.startAt, const Duration(seconds: 90));
      expect(link.isPlaylist, isTrue);
      expect(
        link.uri.toString(),
        'https://www.youtube.com/watch?v=dQw4w9WgXcQ&list=PL123&t=90s',
      );
    });

    test('shorts and live links resolve to the same video', () {
      expect(
        MediaLinkParser.parse('https://youtube.com/shorts/dQw4w9WgXcQ').videoId,
        'dQw4w9WgXcQ',
      );
      expect(
        MediaLinkParser.parse('https://www.youtube.com/live/dQw4w9WgXcQ')
            .videoId,
        'dQw4w9WgXcQ',
      );
      expect(
        MediaLinkParser.parse('https://www.youtube.com/embed/dQw4w9WgXcQ')
            .videoId,
        'dQw4w9WgXcQ',
      );
    });

    test('playlist-only links have no video id', () {
      final link = MediaLinkParser.parse(
        'https://www.youtube.com/playlist?list=PLabc123',
      );

      expect(link.videoId, isNull);
      expect(link.playlistId, 'PLabc123');
      expect(link.isPlaylist, isTrue);
      expect(
        link.uri.toString(),
        'https://www.youtube.com/playlist?list=PLabc123',
      );
    });

    test('YouTube Music stays on the music host and is audio-first', () {
      final link = MediaLinkParser.parse(
        'https://music.youtube.com/watch?v=dQw4w9WgXcQ',
      );

      expect(link.source, MediaSource.youtubeMusic);
      expect(link.isAudioSource, isTrue);
      expect(
        link.uri.toString(),
        'https://music.youtube.com/watch?v=dQw4w9WgXcQ',
      );
    });

    test('rejects YouTube links without a video or playlist', () {
      expect(
        () => MediaLinkParser.parse('https://www.youtube.com/feed/trending'),
        throwsFormatException,
      );
      expect(
        () => MediaLinkParser.parse('https://youtu.be/tooShort'),
        throwsFormatException,
      );
    });
  });

  group('other sources', () {
    test('SoundCloud tracks and sets', () {
      final track = MediaLinkParser.parse(
        'https://soundcloud.com/artist/track-name',
      );
      expect(track.source, MediaSource.soundcloud);
      expect(track.isPlaylist, isFalse);
      expect(track.isAudioSource, isTrue);

      final set = MediaLinkParser.parse(
        'https://soundcloud.com/artist/sets/mixtape',
      );
      expect(set.isPlaylist, isTrue);
    });

    test('Vimeo ids', () {
      final link = MediaLinkParser.parse('https://vimeo.com/76979871');
      expect(link.source, MediaSource.vimeo);
      expect(link.videoId, '76979871');

      final player = MediaLinkParser.parse(
        'https://player.vimeo.com/video/76979871',
      );
      expect(player.videoId, '76979871');
    });

    test('direct media files and generic pages', () {
      final file = MediaLinkParser.parse('https://cdn.example.com/clip.MP4');
      expect(file.source, MediaSource.direct);

      final page = MediaLinkParser.parse('https://example.com/watch/123');
      expect(page.source, MediaSource.web);
    });
  });

  group('input handling', () {
    test('accepts bare domains', () {
      final link = MediaLinkParser.parse('youtu.be/dQw4w9WgXcQ');
      expect(link.videoId, 'dQw4w9WgXcQ');
      expect(link.uri.scheme, 'https');
    });

    test('pulls a link out of surrounding text and punctuation', () {
      final link = MediaLinkParser.parse(
        'check this out: https://youtu.be/dQw4w9WgXcQ).',
      );
      expect(link.videoId, 'dQw4w9WgXcQ');
      expect(link.raw, startsWith('check this out'));
    });

    test('trims whitespace', () {
      final link = MediaLinkParser.parse('  https://vimeo.com/1  ');
      expect(link.videoId, '1');
      expect(link.raw, 'https://vimeo.com/1');
    });

    test('parses human and clock start times', () {
      Duration? start(String url) => MediaLinkParser.parse(url).startAt;

      expect(
        start('https://youtu.be/dQw4w9WgXcQ?t=1m30s'),
        const Duration(minutes: 1, seconds: 30),
      );
      expect(
        start('https://youtu.be/dQw4w9WgXcQ?t=1:02:03'),
        const Duration(hours: 1, minutes: 2, seconds: 3),
      );
      expect(
        start('https://youtu.be/dQw4w9WgXcQ?t=45'),
        const Duration(seconds: 45),
      );
    });

    test('rejects empty text, plain words and non-web schemes', () {
      expect(() => MediaLinkParser.parse('   '), throwsFormatException);
      expect(() => MediaLinkParser.parse('not a link'), throwsFormatException);
      expect(
        () => MediaLinkParser.parse('ftp://example.com/file.mp4'),
        throwsFormatException,
      );
      expect(
        () => MediaLinkParser.parse('javascript:alert(1)'),
        throwsFormatException,
      );
    });
  });
}
