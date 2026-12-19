import 'dart:convert';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/engine/download_engine.dart';
import '../../core/engine/download_engine_provider.dart';
import '../../core/engine/media_metadata.dart';
import '../../core/links/media_link.dart';
import 'download_queue.dart';

/// A link plus everything the engine could learn about it.
@immutable
class InspectedLink {
  const InspectedLink({
    required this.link,
    required this.metadata,
    this.loadFullMetadata,
  });

  final MediaLink link;
  final MediaMetadata metadata;
  final Future<MediaMetadata> Function()? loadFullMetadata;

  /// Playlist-only links always download as a collection. A video that happens
  /// to carry a `list=` parameter starts as a single tape and can opt in.
  bool get startsAsPlaylist =>
      (link.isPlaylist && link.videoId == null) ||
      (!link.isYouTube && metadata.isPlaylist);

  int get playlistLength =>
      metadata.entries.isNotEmpty ? metadata.entries.length : 0;
}

/// Parses pasted text and asks the engine for metadata before downloading.
class DownloadService {
  DownloadService(
    this._engine, {
    this.isYouTubeCoolingDown,
    this.onYouTubeRateLimit,
    this.previewYouTube,
  });

  final DownloadEngine _engine;
  final bool Function()? isYouTubeCoolingDown;
  final void Function()? onYouTubeRateLimit;
  final Future<MediaMetadata> Function(MediaLink)? previewYouTube;

  Future<MediaMetadata> inspectPlaylist(MediaLink link) {
    final uri = link.isYouTube && link.playlistId != null
        ? Uri.https(link.uri.host, '/playlist', {'list': link.playlistId!})
        : link.uri;
    return _fetch(link, uri, playlist: true);
  }

  Future<InspectedLink> inspect(String input) async {
    final link = MediaLinkParser.parse(input);
    final preview = previewYouTube;
    if (preview != null && link.isYouTube && link.videoId != null) {
      _checkYouTubeCooldown(link);
      return InspectedLink(
        link: link,
        metadata: await preview(link),
        loadFullMetadata: () => _fetch(link, link.uri, playlist: false),
      );
    }
    final metadata = await _fetch(
      link,
      link.uri,
      playlist: link.isPlaylist && link.videoId == null,
    );
    return InspectedLink(link: link, metadata: metadata);
  }

  Future<MediaMetadata> _fetch(
    MediaLink link,
    Uri uri, {
    required bool playlist,
  }) async {
    _checkYouTubeCooldown(link);
    try {
      return await _engine.fetchMetadata(uri, playlist: playlist);
    } on YouTubeRateLimitException {
      onYouTubeRateLimit?.call();
      rethrow;
    }
  }

  void _checkYouTubeCooldown(MediaLink link) {
    if (link.isYouTube && isYouTubeCoolingDown?.call() == true) {
      throw const YouTubeRateLimitException();
    }
  }
}

Future<MediaMetadata> _previewYouTube(MediaLink link) async {
  final videoId = link.videoId!;
  final watch = Uri.https('www.youtube.com', '/watch', {'v': videoId});
  final endpoint = Uri.https('www.youtube.com', '/oembed', {
    'url': watch.toString(),
    'format': 'json',
  });
  final client = HttpClient();
  try {
    final payload = await (() async {
      final request = await client.getUrl(endpoint);
      final response = await request.close();
      if (response.statusCode != HttpStatus.ok) return null;
      final json = jsonDecode(await utf8.decoder.bind(response).join());
      return json is Map<String, dynamic> ? json : null;
    })().timeout(const Duration(seconds: 4));
    final title = payload?['title'];
    final channel = payload?['author_name'];
    final thumbnail = payload?['thumbnail_url'];
    return MediaMetadata(
      id: videoId,
      title: title is String && title.isNotEmpty ? title : 'YouTube video',
      channel: channel is String ? channel : null,
      thumbnailUrl: thumbnail is String ? thumbnail : null,
      webpageUrl: link.uri,
    );
  } on Object {
    // The stream lookup can still get the details when the public preview
    // request is unavailable, so open the options with a placeholder.
    return MediaMetadata(
      id: videoId,
      title: 'YouTube video',
      webpageUrl: link.uri,
    );
  } finally {
    client.close(force: true);
  }
}

final downloadServiceProvider = Provider<DownloadService>((ref) {
  return DownloadService(
    ref.watch(downloadEngineProvider),
    previewYouTube: Platform.isAndroid ? _previewYouTube : null,
    isYouTubeCoolingDown: () =>
        ref.mounted && ref.read(downloadQueueProvider).youtubeCoolingDown,
    onYouTubeRateLimit: () {
      if (ref.mounted) ref.read(downloadQueueProvider.notifier).deferYouTube();
    },
  );
});
