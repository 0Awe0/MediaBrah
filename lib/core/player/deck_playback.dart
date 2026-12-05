import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:just_audio/just_audio.dart';

import '../models/media_item.dart';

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
  bool _loading = false;
  String? _error;
  bool _disposed = false;

  /// Creates the platform player lazily so widget tests and idle sessions do
  /// not touch audio plugins.
  AudioPlayer get player {
    final existing = _player;
    if (existing != null) return existing;
    final created = AudioPlayer();
    _player = created;
    _subscriptions = [
      created.playerStateStream.listen((_) => _notify()),
      created.positionStream.listen((_) => _notify()),
      created.durationStream.listen((_) => _notify()),
    ];
    return created;
  }

  @override
  MediaItem? get current => _current;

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
      rethrow;
    } finally {
      _loading = false;
      _notify();
    }
  }

  @override
  Future<void> playItem(MediaItem item) async {
    try {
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

  @override
  Future<void> stop() async {
    final active = _player;
    if (active != null) {
      await active.pause();
      await active.seek(Duration.zero);
    }
    _current = null;
    _error = null;
    _notify();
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
    _player?.dispose();
    super.dispose();
  }
}

final deckPlaybackProvider = Provider<DeckPlayback>((ref) {
  final deck = DeckPlayback();
  ref.onDispose(deck.dispose);
  return deck;
});
