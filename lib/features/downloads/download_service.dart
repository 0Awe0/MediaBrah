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
  const InspectedLink({required this.link, required this.metadata});

  final MediaLink link;
  final MediaMetadata metadata;

  /// Playlist-only links always download as a collection. A video that happens
  /// to carry a `list=` parameter starts as a single tape and can opt in.
  bool get startsAsPlaylist => link.isPlaylist && link.videoId == null;

  int get playlistLength =>
      metadata.entries.isNotEmpty ? metadata.entries.length : 0;
}

/// Parses pasted text and asks the engine for metadata before downloading.
class DownloadService {
  DownloadService(
    this._engine, {
    this.isYouTubeCoolingDown,
    this.onYouTubeRateLimit,
  });

  final DownloadEngine _engine;
  final bool Function()? isYouTubeCoolingDown;
  final void Function()? onYouTubeRateLimit;

  Future<MediaMetadata> inspectPlaylist(MediaLink link) {
    final uri = link.isYouTube && link.playlistId != null
        ? Uri.https(link.uri.host, '/playlist', {'list': link.playlistId!})
        : link.uri;
    return _fetch(link, uri, playlist: true);
  }

  Future<InspectedLink> inspect(String input) async {
    final link = MediaLinkParser.parse(input);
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
    if (link.isYouTube && isYouTubeCoolingDown?.call() == true) {
      throw const YouTubeRateLimitException();
    }
    try {
      return await _engine.fetchMetadata(uri, playlist: playlist);
    } on YouTubeRateLimitException {
      onYouTubeRateLimit?.call();
      rethrow;
    }
  }
}

final downloadServiceProvider = Provider<DownloadService>((ref) {
  return DownloadService(
    ref.watch(downloadEngineProvider),
    isYouTubeCoolingDown: () =>
        ref.mounted && ref.read(downloadQueueProvider).youtubeCoolingDown,
    onYouTubeRateLimit: () {
      if (ref.mounted) ref.read(downloadQueueProvider.notifier).deferYouTube();
    },
  );
});
