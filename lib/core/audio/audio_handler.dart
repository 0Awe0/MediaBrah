import 'dart:io';

import 'package:audio_service/audio_service.dart';
import 'package:just_audio/just_audio.dart';

/// Minimal background audio handler wrapping a single [AudioPlayer].
///
/// Wired up in `main()` via `AudioService.init`. Falls back gracefully when
/// the platform does not support background audio.
class MediaBrahAudioHandler extends BaseAudioHandler with SeekHandler {
  MediaBrahAudioHandler() {
    _player.playbackEventStream.listen(_broadcastState, onError: (Object _) {});
    _player.processingStateStream.listen((state) {
      if (state == ProcessingState.completed) {
        playbackState.add(
          playbackState.value.copyWith(
            processingState: AudioProcessingState.completed,
          ),
        );
      }
    });
  }

  /// Equalizer attached to the shared player when the platform supports it.
  final AndroidEqualizer? _equalizer = Platform.isAndroid
      ? AndroidEqualizer()
      : null;

  late final AudioPlayer _player = AudioPlayer(
    audioPipeline: AudioPipeline(
      androidAudioEffects: _equalizer == null ? const [] : [_equalizer],
    ),
  );

  AudioPlayer get player => _player;
  AndroidEqualizer? get equalizer => _equalizer;

  Future<void> loadUri(Uri uri, {String? title, String? artist}) async {
    mediaItem.add(
      MediaItem(
        id: uri.toString(),
        title: title ?? 'Unknown tape',
        artist: artist,
        playable: true,
      ),
    );
    await _player.setAudioSource(AudioSource.uri(uri));
  }

  Future<void> loadFile(
    String path, {
    String? title,
    String? artist,
    Duration? duration,
  }) async {
    mediaItem.add(
      MediaItem(
        id: path,
        title: title ?? 'Unknown tape',
        artist: artist,
        duration: duration,
        playable: true,
      ),
    );
    await _player.setFilePath(path);
  }

  @override
  Future<void> play() => _player.play();

  @override
  Future<void> pause() => _player.pause();

  @override
  Future<void> seek(Duration position) => _player.seek(position);

  @override
  Future<void> fastForward() =>
      _player.seek(_player.position + const Duration(seconds: 10));

  @override
  Future<void> rewind() =>
      _player.seek(_player.position - const Duration(seconds: 10));

  @override
  Future<void> stop() async {
    await _player.stop();
    return super.stop();
  }

  void _broadcastState(PlaybackEvent event) {
    final playing = _player.playing;
    playbackState.add(
      playbackState.value.copyWith(
        controls: [
          MediaControl.rewind,
          if (playing) MediaControl.pause else MediaControl.play,
          MediaControl.fastForward,
          MediaControl.stop,
        ],
        systemActions: const {
          MediaAction.seek,
          MediaAction.seekForward,
          MediaAction.seekBackward,
        },
        androidCompactActionIndices: const [0, 1, 2],
        processingState: _mapProcessingState(_player.processingState),
        playing: playing,
        updatePosition: _player.position,
        bufferedPosition: _player.bufferedPosition,
        speed: _player.speed,
      ),
    );
  }

  AudioProcessingState _mapProcessingState(ProcessingState state) {
    switch (state) {
      case ProcessingState.idle:
        return AudioProcessingState.idle;
      case ProcessingState.loading:
        return AudioProcessingState.loading;
      case ProcessingState.buffering:
        return AudioProcessingState.buffering;
      case ProcessingState.ready:
        return AudioProcessingState.ready;
      case ProcessingState.completed:
        return AudioProcessingState.completed;
    }
  }
}
