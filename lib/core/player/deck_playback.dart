import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:just_audio/just_audio.dart';

import '../models/media_item.dart';
import '../services/windows_media_controls.dart';

/// The controls the wide desktop deck needs from a playback source. Keeping
/// this as an interface lets the panel be tested with a fake player.
abstract class DeckPlaybackController implements Listenable {
  MediaItem? get current;
  bool get playing;
  bool get loading;
  String? get error;
  Duration get position;
  Duration? get duration;

  Future<void> playItem(MediaItem item);
  Future<void> toggle();
  Future<void> seek(Duration position);
  Future<void> skip(Duration offset);
  Future<void> stop();
}

/// One shared audio player for the Windows desktop deck and the full-screen
/// music player. Sharing prevents two tracks from playing at once when the
/// user moves between the shelf and the player.
class DeckPlayback extends ChangeNotifier implements DeckPlaybackController {
  AudioPlayer? _player;
  List<StreamSubscription<dynamic>> _subscriptions = const [];
  MediaItem? _current;
  List<MediaItem> _queue = const [];
  List<String>? _shuffledOrder;
  bool _loading = false;
  String? _error;
  bool _disposed = false;
  WindowsMediaControls? _mediaControls;
  Future<void> Function()? _onMediaNext;
  Future<void> Function()? _onMediaPrevious;
  String _mediaSignature = '';
  DateTime _lastMediaPush = DateTime.fromMillisecondsSinceEpoch(0);

  /// Creates the platform player lazily so widget tests and idle sessions do
  /// not touch audio plugins.
  AudioPlayer get player {
    final existing = _player;
    if (existing != null) return existing;
    final created = AudioPlayer();
    _player = created;
    _subscriptions = [
      created.playerStateStream.listen((_) {
        _notify();
        _pushMediaControls();
      }),
      created.positionStream.listen((_) {
        _notify();
        _pushMediaControls();
      }),
      created.durationStream.listen((_) {
        _notify();
        _pushMediaControls(force: true);
      }),
    ];
    if (Platform.isWindows) {
      _mediaControls ??= WindowsMediaControls(
        onButton: _handleMediaButton,
        onSeek: (position) => unawaited(seek(position)),
      );
    }
    return created;
  }

  /// Wires the Windows media flyout's next/previous buttons to the full
  /// player's in-memory queue while that screen is alive.
  void setSkipHandlers({
    Future<void> Function()? onNext,
    Future<void> Function()? onPrevious,
    required bool enabled,
    List<MediaItem>? queue,
    List<String>? shuffledOrder,
  }) {
    if (queue != null) {
      _queue = List.unmodifiable(queue);
      _shuffledOrder = shuffledOrder == null
          ? null
          : List.unmodifiable(shuffledOrder);
    }
    _onMediaNext = enabled ? onNext : null;
    _onMediaPrevious = enabled ? onPrevious : null;
    _pushMediaControls(force: true);
  }

  @override
  MediaItem? get current => _current;

  /// The full player's last queue, retained while the deck stays active.
  List<MediaItem> get queue => _queue;
  List<String>? get shuffledOrder => _shuffledOrder;

  @override
  bool get playing =>
      _player?.playing == true &&
      _player?.processingState != ProcessingState.completed;

  @override
  bool get loading => _loading;

  @override
  String? get error => _error;

  @override
  Duration get position => _player?.position ?? Duration.zero;

  @override
  Duration? get duration => _player?.duration;

  /// True when [item] is already the loaded source, so opening the full player
  /// can continue from the current position instead of restarting.
  bool isLoaded(MediaItem item) =>
      _current?.id == item.id &&
      !_loading &&
      _error == null &&
      _player != null &&
      _player!.audioSource != null;

  Future<void> load(MediaItem item) async {
    if (isLoaded(item)) {
      _current = item;
      return;
    }
    _current = item;
    _loading = true;
    _error = null;
    _notify();
    _pushMediaControls(force: true);
    try {
      final file = File(item.localPath);
      if (item.localPath.trim().isNotEmpty && file.existsSync()) {
        await player.setFilePath(file.path);
      } else if (item.sourceUrl?.trim().isNotEmpty ?? false) {
        await player.setUrl(item.sourceUrl!);
      } else {
        throw StateError('No playable source');
      }
    } catch (_) {
      _error = 'Could not play this tape.';
      _pushMediaControls(force: true);
      rethrow;
    } finally {
      _loading = false;
      _notify();
    }
  }

  @override
  Future<void> playItem(MediaItem item) async {
    try {
      if (!isLoaded(item)) {
        _queue = List.unmodifiable([item]);
        _shuffledOrder = null;
      }
      await load(item);
      if (player.processingState == ProcessingState.completed) {
        await player.seek(Duration.zero);
      }
      await player.play();
    } catch (_) {
      // [load] already recorded a friendly message for the deck.
    }
  }

  @override
  Future<void> toggle() async {
    final active = _player;
    if (active == null) {
      final item = _current;
      if (item != null) await playItem(item);
      return;
    }
    if (active.processingState == ProcessingState.completed) {
      await active.seek(Duration.zero);
      await active.play();
      return;
    }
    if (active.playing) {
      await active.pause();
    } else {
      await active.play();
    }
  }

  @override
  Future<void> seek(Duration position) async {
    final active = _player;
    if (active == null) return;
    var target = position;
    if (target < Duration.zero) target = Duration.zero;
    final total = active.duration;
    if (total != null && target > total) target = total;
    await active.seek(target);
  }

  @override
  Future<void> skip(Duration offset) => seek(position + offset);

  /// Drops a tape from the retained queue without touching playback.
  void removeFromQueue(String id) {
    final hasQueued = _queue.any((item) => item.id == id);
    final hasShuffled = _shuffledOrder?.contains(id) ?? false;
    if (!hasQueued && !hasShuffled) return;
    if (hasQueued) {
      _queue = List.unmodifiable(_queue.where((item) => item.id != id));
    }
    if (hasShuffled) {
      _shuffledOrder = List.unmodifiable(
        _shuffledOrder!.where((itemId) => itemId != id),
      );
    }
    _notify();
  }

  @override
  Future<void> stop() async {
    final active = _player;
    if (active != null) {
      await active.pause();
      await active.seek(Duration.zero);
    }
    _current = null;
    _queue = const [];
    _shuffledOrder = null;
    _error = null;
    _notify();
    _pushMediaControls(force: true);
  }

  String? _thumbnailFor(MediaItem? item) {
    if (item == null) return null;
    final path = item.thumbnailPath;
    if (path != null && path.isNotEmpty && File(path).existsSync()) {
      return Uri.file(path).toString();
    }
    final url = item.thumbnailUrl;
    if (url != null && url.trim().isNotEmpty) return url;
    return null;
  }

  void _pushMediaControls({bool force = false}) {
    final controls = _mediaControls;
    if (controls == null || _disposed) return;
    final item = _current;
    final now = DateTime.now();
    if (item == null) {
      if (_mediaSignature.isEmpty) return;
      _mediaSignature = '';
      _lastMediaPush = now;
      unawaited(controls.clear());
      return;
    }
    final signature = [
      item.id,
      playing,
      _onMediaNext != null,
      _onMediaPrevious != null,
    ].join('|');
    final due =
        force ||
        signature != _mediaSignature ||
        now.difference(_lastMediaPush) >= const Duration(milliseconds: 900);
    if (!due) return;
    _mediaSignature = signature;
    _lastMediaPush = now;
    final total =
        duration ??
        (item.durationSeconds == null
            ? Duration.zero
            : Duration(seconds: item.durationSeconds!));
    unawaited(
      controls.update(
        title: item.title,
        artist: item.artistLabel,
        album: item.audioTags?.album,
        thumbnail: _thumbnailFor(item),
        duration: total,
        position: position,
        playing: playing,
        canNext: _onMediaNext != null,
        canPrevious: _onMediaPrevious != null,
      ),
    );
  }

  void _handleMediaButton(String button) {
    switch (button) {
      case 'play':
        unawaited(toggle());
        return;
      case 'pause':
        final active = _player;
        if (active != null) unawaited(active.pause());
        return;
      case 'stop':
        unawaited(stop());
        return;
      case 'next':
        final next = _onMediaNext;
        if (next != null) unawaited(next());
        return;
      case 'previous':
        final previous = _onMediaPrevious;
        if (previous != null) unawaited(previous());
        return;
      case 'fastForward':
        unawaited(skip(const Duration(seconds: 10)));
        return;
      case 'rewind':
        unawaited(skip(const Duration(seconds: -10)));
        return;
    }
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    for (final subscription in _subscriptions) {
      subscription.cancel();
    }
    _mediaControls?.dispose();
    _player?.dispose();
    super.dispose();
  }
}

final deckPlaybackProvider = Provider<DeckPlayback>((ref) {
  final deck = DeckPlayback();
  ref.onDispose(deck.dispose);
  return deck;
});
