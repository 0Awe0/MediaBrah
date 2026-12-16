import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:mediabrah/core/lyrics/lrc_parser.dart';
import 'package:mediabrah/core/lyrics/track_lyrics.dart';
import 'package:mediabrah/core/models/audio_tags.dart';
import 'package:mediabrah/core/models/media_item.dart';
import 'package:path/path.dart' as p;

MediaItem track({
  required String title,
  String path = '',
  String? channel,
  String? sourceUrl,
  AudioTags? tags,
}) => MediaItem(
  id: 'track',
  title: title,
  localPath: path,
  sourceUrl: sourceUrl,
  kind: MediaKind.audio,
  format: 'mp3',
  createdAt: DateTime(2026),
  channel: channel,
  audioTags: tags,
  durationSeconds: 213,
);

void main() {
  test('lookup uses tagged song details or cleans a YouTube music title', () {
    final item = track(
      title: 'Uploader - Different Title',
      path: 'private/folder/file.mp3',
      channel: 'Uploader',
      sourceUrl: 'https://youtu.be/abcdefghijk',
      tags: const AudioTags(
        title: 'Real Song',
        artist: 'Real Artist',
        album: 'Album',
      ),
    );
    final uri = TrackLyrics.lookupUri(item)!;
    expect(uri.host, 'lrclib.net');
    expect(uri.queryParameters, {
      'track_name': 'Real Song',
      'artist_name': 'Real Artist',
      'album_name': 'Album',
      'duration': '213',
    });
    final copiedTitle = 'Real Artist - Real Song (Official Music Video)';
    final downloaded = track(
      title: copiedTitle,
      channel: 'Uploader',
      sourceUrl: 'https://youtu.be/abcdefghijk',
      tags: AudioTags(title: copiedTitle, artist: 'Uploader'),
    );
    expect(
      TrackLyrics.lookupUri(downloaded)?.queryParameters['track_name'],
      'Real Song',
    );
    expect(
      TrackLyrics.lookupUri(downloaded)?.queryParameters['artist_name'],
      'Real Artist',
    );
    expect(TrackLyrics.lookupUri(track(title: 'filename')), isNull);
  });

  test('lookup preserves tagged artist and ignores blank tags', () {
    final tagged = track(
      title: 'Uploader - Ignored',
      sourceUrl: 'https://youtu.be/abcdefghijk',
      channel: 'Uploader',
      tags: const AudioTags(
        title: 'Tagged Title',
        artist: 'Band - Topic',
        albumArtist: 'Album Artist',
      ),
    );
    expect(TrackLyrics.lookupUri(tagged)?.queryParameters, {
      'track_name': 'Tagged Title',
      'artist_name': 'Band - Topic',
      'duration': '213',
    });

    final blank = track(
      title: 'Song',
      channel: 'Channel',
      tags: const AudioTags(title: ' ', artist: '', album: ' '),
    );
    expect(TrackLyrics.lookupUri(blank)?.queryParameters, {
      'track_name': 'Song',
      'artist_name': 'Channel',
      'duration': '213',
    });

    final albumArtist = track(
      title: 'Song',
      tags: const AudioTags(artist: ' ', albumArtist: 'Album Artist'),
    );
    expect(
      TrackLyrics.lookupUri(albumArtist)?.queryParameters['artist_name'],
      'Album Artist',
    );
  });

  test('save fills an empty sidecar left by an interrupted write', () async {
    final dir = await Directory.systemTemp.createTemp('mediabrah-lyrics-');
    addTearDown(() => dir.delete(recursive: true));
    final audio = await File(p.join(dir.path, 'song.mp3')).create();
    final sidecar = File(LrcParser.companionPath(audio.path)!);
    await sidecar.writeAsString('  \n');
    final item = track(title: 'Song', path: audio.path);

    await TrackLyrics.save(item, '[00:02.00]Line');
    expect(await TrackLyrics.read(item), '[00:02.00]Line');
    await TrackLyrics.save(item, 'Replacement');
    expect(await TrackLyrics.read(item), '[00:02.00]Line');
  });

  test(
    'sidecar takes precedence; embedded and plain lyrics stay readable',
    () async {
      final dir = await Directory.systemTemp.createTemp('mediabrah-lyrics-');
      addTearDown(() => dir.delete(recursive: true));
      final audio = await File(p.join(dir.path, 'song.mp3')).create();
      final tags = AudioTags.fromMap({'lyrics-eng': 'Embedded\nlyric'});
      final item = track(title: 'Song', path: audio.path, tags: tags);
      expect(AudioTags.fromMap(tags.toJson()).lyrics, 'Embedded\nlyric');
      expect(await TrackLyrics.read(item), 'Embedded\nlyric');
      await TrackLyrics.save(item, '[00:01.20]Synced line');
      await TrackLyrics.save(item, 'Do not overwrite the sidecar');
      final synced = await TrackLyrics.read(item);
      expect(
        LrcParser.parse(synced!).single.time,
        const Duration(milliseconds: 1200),
      );
      expect(LrcParser.parse(synced).single.text, 'Synced line');
      final sidecar = File(LrcParser.companionPath(audio.path)!);
      await sidecar.writeAsString('Plain\nlyrics');
      expect(await TrackLyrics.read(item), 'Plain\nlyrics');
      expect(LrcParser.parse((await TrackLyrics.read(item))!), isEmpty);
    },
  );
}
