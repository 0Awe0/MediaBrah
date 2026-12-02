import 'package:just_audio/just_audio.dart';

/// Plays the optional cassette click/chime sounds. A single player is reused
/// and failures are swallowed so audio issues never break the UI.
class SoundService {
  SoundService._();
  static final SoundService instance = SoundService._();

  AudioPlayer? _player;
  // Off until the app wires it to the user's setting, which also keeps tests
  // and headless runs from touching the audio plugin.
  bool _enabled = false;

  void setEnabled(bool value) => _enabled = value;

  Future<void> click() => _play('assets/sounds/click.wav');
  Future<void> complete() => _play('assets/sounds/chime.wav');

  Future<void> _play(String asset) async {
    if (!_enabled) return;
    try {
      final player = _player ??= AudioPlayer();
      await player.setAsset(asset);
      await player.play();
    } catch (_) {}
  }
}
