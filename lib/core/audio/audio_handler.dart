import 'dart:async';
import 'dart:io';

import 'package:audio_service/audio_service.dart';
import 'package:just_audio/just_audio.dart';
import 'package:path/path.dart' as p;

import '../models/media_item.dart' as model;
import '../player/playback_order.dart';
import '../settings/player_preferences.dart';

typedef _Track = ({model.MediaItem item, MediaItem media});

/// Owns the Android playback queue for the lifetime of the audio service.
/// just_audio advances the native playlist without a player screen callback.
class MediaBrahAudioHandler extends BaseAudioHandler with SeekHandler {
  MediaBrahAudioHandler({AudioPlayer? player}) {
    _player =
        player ??
        AudioPlayer(
          audioPipeline: AudioPipeline(
            androidAudioEffects: _equalizer == null ? const [] : [_equalizer],
          ),
        );
    _player.playbackEventStream.listen(
      (_) => _emitState(),
      onError: (Object _) {},
    );
    _player.sequenceStateStream.listen(_publishQueue);
    _player.playerStateStream.listen((state) {
      _emitState();
      if (state.playing && state.processingState == ProcessingState.completed) {
        unawaited(
          _run(() async {
            if (!_player.playing ||
                _player.processingState != ProcessingState.completed) {
              return;
            }
            await _player.pause();
            await _player.seek(Duration.zero);
          }).catchError((Object _) {}),
        );
      }
    });
  }

  final AndroidEqualizer? _equalizer = Platform.isAndroid
      ? AndroidEqualizer()
      : null;
  late final AudioPlayer _player;
  Future<void> _pending = Future<void>.value();
  List<IndexedAudioSource>? _publishedSequence;
  int? _previousQueueIndex;
  bool _reshufflingPass = false;

  AudioPlayer get player => _player;
  AndroidEqualizer? get equalizer => _equalizer;
  model.MediaItem? get currentItem {
    final track = _player.sequenceState.currentSource?.tag;
    return track is _Track ? track.item : null;
  }

  List<String> get playbackOrder => [
    for (final source in _player.sequenceState.effectiveSequence)
      if (source.tag case final _Track track) track.item.id,
  ];

  List<model.MediaItem> itemsIn(SequenceState state) => [
    for (final source in state.sequence)
      if (source.tag case final _Track track) track.item,
  ];

  Future<void> _run(Future<void> Function() operation) {
    final result = _pending.then((_) => operation());
    _pending = result.catchError((Object _) {});
    return result;
  }

  Future<void> loadQueue(
    List<model.MediaItem> items, {
    required model.MediaItem initial,
    required bool shuffle,
    required LoopMode repeat,
    Duration? startAt,
  }) => _run(() async {
    _previousQueueIndex = null;
    final playable = <({model.MediaItem item, UriAudioSource source})>[];
    for (final item in items) {
      final source = _sourceFor(item);
      if (source != null) playable.add((item: item, source: source));
    }
    if (playable.isEmpty) {
      throw StateError('No playable tapes in this queue.');
    }
    final sources = [for (final entry in playable) entry.source];
    var index = playable.indexWhere((entry) => entry.item.id == initial.id);
    // A missing or unsupported requested tape should not block the rest of
    // the queue; start from the first playable entry instead.
    if (index < 0) index = 0;

    final selected = playable[index].item;
    final current = _player.sequenceState.currentSource;
    final requested = sources[index];
    final sameTrack =
        current is UriAudioSource &&
        current.uri == requested.uri &&
        (current.tag as _Track).item.id == selected.id;
    final existing = _player.sequence;
    final sameQueue =
        existing.length == sources.length &&
        sources.indexed.every((entry) {
          final (i, source) = entry;
          final previous = existing[i];
          return previous is UriAudioSource &&
              previous.uri == source.uri &&
              (previous.tag as _Track).item.id ==
                  (source.tag as _Track).item.id;
        });
    final reload =
        !sameTrack ||
        !sameQueue ||
        _player.processingState == ProcessingState.idle;
    if (reload) {
      await _player.setAudioSources(
        sources,
        initialIndex: index,
        initialPosition: sameTrack ? _player.position : startAt,
      );
    }
    await _applyShuffle(shuffle, reshuffle: reload);
    await _player.setLoopMode(repeat);
    _emitState();
  });

  UriAudioSource? _sourceFor(model.MediaItem item) {
    final file = File(item.localPath);
    final uri = item.localPath.isNotEmpty && file.existsSync()
        ? file.absolute.uri
        : Uri.tryParse(item.sourceUrl?.trim() ?? '');
    if (uri == null || !uri.hasScheme) return null;
    final thumbnail = item.thumbnailPath;
    final artwork = thumbnail != null && File(thumbnail).existsSync()
        ? File(thumbnail).absolute.uri
        : Uri.tryParse(item.thumbnailUrl ?? '');
    return AudioSource.uri(
      uri,
      tag: (
        item: item,
        media: MediaItem(
          id: item.id,
          title: item.title,
          artist: item.artistLabel,
          album: item.audioTags?.album,
          genre: item.audioTags?.genre,
          duration: item.durationSeconds == null
              ? null
              : Duration(seconds: item.durationSeconds!),
          artUri: artwork?.hasScheme == true ? artwork : null,
        ),
      ),
    );
  }

  void _publishQueue(SequenceState state) {
    if (!identical(state.sequence, _publishedSequence)) {
      _publishedSequence = state.sequence;
      final tracks = state.sequence
          .map((source) => source.tag)
          .whereType<_Track>();
      queue.add(tracks.map((track) => track.media).toList(growable: false));
    }
    final track = state.currentSource?.tag;
    mediaItem.add(track is _Track ? track.media : null);
    _emitState();
    _reshuffleOnWrap(state);
  }

  /// Repeat-all would otherwise replay the same shuffled rotation forever.
  /// When the native queue wraps from this pass's last tape back to its first,
  /// draw a new order so the next cycle is genuinely random.
  void _reshuffleOnWrap(SequenceState state) {
    final index = state.currentIndex;
    final previous = _previousQueueIndex;
    _previousQueueIndex = index;
    if (index == null || previous == null || index == previous) return;
    if (!_player.shuffleModeEnabled || _player.loopMode != LoopMode.all) return;
    if (_reshufflingPass) return;
    final order = _player.effectiveIndices;
    if (order.length < 2) return;
    final wrapped =
        order.indexOf(previous) == order.length - 1 &&
        order.indexOf(index) == 0;
    if (!wrapped) return;
    _reshufflingPass = true;
    unawaited(
      _run(() => _player.shuffle())
          .catchError((Object _) {})
          .whenComplete(() => _reshufflingPass = false),
    );
  }

  @override
  Future<void> play() => _player.play();

  @override
  Future<void> pause() => _player.pause();

  @override
  Future<void> seek(Duration position) => _player.seek(position);

  @override
  Future<void> skipToNext() => _run(() => _skip(1));

  @override
  Future<void> skipToPrevious() => _run(() => _skip(-1));

  @override
  Future<void> skipToQueueItem(int index) => _run(() => _playAt(index));

  Future<void> _skip(int offset) async {
    final order = _player.effectiveIndices;
    final index = order.indexOf(_player.currentIndex ?? -1);
    if (order.length < 2 || index < 0) return;
    // Explicit skips should still move to another tape in repeat-one mode.
    await _playAt(order[(index + offset) % order.length]);
  }

  Future<void> _playAt(int index) async {
    if (index < 0 || index >= _player.sequence.length) return;
    await _player.seek(Duration.zero, index: index);
    if (!_player.playing) unawaited(play().catchError((Object _) {}));
  }

  Future<void> _applyShuffle(bool enabled, {bool reshuffle = false}) async {
    if (enabled && (reshuffle || !_player.shuffleModeEnabled)) {
      await _player.shuffle();
    }
    await _player.setShuffleModeEnabled(enabled);
  }

  @override
  Future<void> setShuffleMode(AudioServiceShuffleMode shuffleMode) =>
      _run(() async {
        final enabled = shuffleMode != AudioServiceShuffleMode.none;
        await _applyShuffle(enabled);
        PlayerPreferences().saveMusic(shuffle: enabled);
      });

  Future<void> shuffleAll() => _run(() async {
    if (_player.sequence.length < 2) return;
    await _applyShuffle(true, reshuffle: true);
    PlayerPreferences().saveMusic(shuffle: true);
    await _skip(1);
  });

  @override
  Future<void> setRepeatMode(AudioServiceRepeatMode repeatMode) => _run(
    () => _setRepeat(switch (repeatMode) {
      AudioServiceRepeatMode.none => LoopMode.off,
      AudioServiceRepeatMode.one => LoopMode.one,
      _ => LoopMode.all,
    }),
  );

  Future<void> cycleRepeatMode() =>
      _run(() => _setRepeat(_player.loopMode.nextMusicMode));

  Future<void> _setRepeat(LoopMode repeat) async {
    await _player.setLoopMode(repeat);
    PlayerPreferences().saveMusic(repeat: repeat.name);
    _emitState();
  }

  Future<void> moveTrack(int from, int to) => _run(() async {
    final count = _player.sequence.length;
    if (from >= 0 && from < count && to >= 0 && to < count) {
      await _player.moveAudioSource(from, to);
    }
  });

  Future<void> removeTrack(String id) => _run(() async {
    final sequence = _player.sequence;
    final index = sequence.indexWhere((source) {
      final track = source.tag;
      return track is _Track && track.item.id == id;
    });
    if (sequence.length > 1 && index >= 0) {
      await _player.removeAudioSourceAt(index);
    }
  });

  /// Unlike queue editing, deleting a file can also remove the last track.
  Future<void> releaseFile(String path) => _run(() async {
    for (var i = _player.sequence.length - 1; i >= 0; i--) {
      final track = _player.sequence[i].tag;
      if (track is! _Track || !p.equals(track.item.localPath, path)) continue;
      if (_player.currentIndex == i) await _player.pause();
      if (_player.sequence.length == 1) {
        await _player.stop();
        await _player.clearAudioSources();
      } else {
        await _player.removeAudioSourceAt(i);
      }
    }
  });

  Future<void> hidePrivateTracks(
    Set<String> privateIds, {
    bool includeCurrent = false,
  }) => _run(() async {
    for (var i = _player.sequence.length - 1; i >= 0; i--) {
      final track = _player.sequence[i].tag;
      if (track is! _Track ||
          !(track.item.isPrivate || privateIds.contains(track.item.id))) {
        continue;
      }
      final isCurrent = i == _player.currentIndex;
      if (isCurrent && !includeCurrent) continue;
      if (isCurrent) await _player.pause();
      if (_player.sequence.length > 1) {
        await _player.removeAudioSourceAt(i);
      } else {
        await _player.pause();
      }
    }
  });

  Future<void> clearUpcoming() => _run(() async {
    final index = _player.currentIndex;
    final count = _player.sequence.length;
    if (index == null || index >= count) return;
    if (index + 1 < count) {
      await _player.removeAudioSourceRange(index + 1, count);
    }
    if (index > 0) await _player.removeAudioSourceRange(0, index);
  });

  @override
  Future<void> fastForward() =>
      _player.seek(_player.position + const Duration(seconds: 10));

  @override
  Future<void> rewind() =>
      _player.seek(_player.position - const Duration(seconds: 10));

  @override
  Future<void> stop() => _run(() async {
    await _player.stop();
    await super.stop();
  });

  void _emitState() {
    final playing = _player.playing;
    final canSkip = _player.sequence.length > 1;
    playbackState.add(
      playbackState.value.copyWith(
        controls: [
          if (canSkip) MediaControl.skipToPrevious else MediaControl.rewind,
          if (playing) MediaControl.pause else MediaControl.play,
          if (canSkip) MediaControl.skipToNext else MediaControl.fastForward,
          MediaControl.stop,
        ],
        systemActions: const {
          MediaAction.seek,
          MediaAction.seekForward,
          MediaAction.seekBackward,
        },
        androidCompactActionIndices: const [0, 1, 2],
        processingState: switch (_player.processingState) {
          ProcessingState.idle => AudioProcessingState.idle,
          ProcessingState.loading => AudioProcessingState.loading,
          ProcessingState.buffering => AudioProcessingState.buffering,
          ProcessingState.ready => AudioProcessingState.ready,
          ProcessingState.completed => AudioProcessingState.completed,
        },
        playing: playing,
        updatePosition: _player.position,
        bufferedPosition: _player.bufferedPosition,
        speed: _player.speed,
        queueIndex: _player.currentIndex,
        shuffleMode: _player.shuffleModeEnabled
            ? AudioServiceShuffleMode.all
            : AudioServiceShuffleMode.none,
        repeatMode: switch (_player.loopMode) {
          LoopMode.off => AudioServiceRepeatMode.none,
          LoopMode.one => AudioServiceRepeatMode.one,
          LoopMode.all => AudioServiceRepeatMode.all,
        },
      ),
    );
  }
}
