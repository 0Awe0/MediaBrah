import 'ui_preferences.dart';

/// Player choices survive navigation and restarts in separate namespaces.
class PlayerPreferences {
  PlayerPreferences({UiPreferences? store}) : _store = store ?? UiPreferences();

  final UiPreferences _store;
  static const speeds = [0.5, 0.75, 1.0, 1.25, 1.5, 2.0];

  double get speed {
    final value = _store.read('videoPlayer')['speed'];
    return value is num && speeds.contains(value) ? value.toDouble() : 1;
  }

  double get musicSpeed {
    final value = _store.read('musicPlayer')['speed'];
    return value is num && speeds.contains(value) ? value.toDouble() : 1;
  }

  double get volume {
    final value = _store.read('videoPlayer')['volume'];
    return value is num && value.isFinite ? value.toDouble().clamp(0, 1) : 1;
  }

  String get fit => savedFit ?? 'contain';

  String? get savedFit {
    final value = _store.read('videoPlayer')['fit'];
    return const ['contain', 'cover', 'fill'].contains(value)
        ? value as String
        : null;
  }

  bool get shuffle => _store.read('musicPlayer')['shuffle'] == true;

  String get repeat {
    final value = _store.read('musicPlayer')['repeat'];
    return const ['off', 'all', 'one'].contains(value)
        ? value as String
        : 'off';
  }

  void saveVideo({double? speed, double? volume, String? fit}) {
    _store.write('videoPlayer', {
      ..._store.read('videoPlayer'),
      'speed': ?speed,
      'volume': ?volume,
      'fit': ?fit,
    });
  }

  void saveMusic({bool? shuffle, String? repeat, double? speed}) {
    _store.write('musicPlayer', {
      ..._store.read('musicPlayer'),
      'shuffle': ?shuffle,
      'repeat': ?repeat,
      if (speed != null && speeds.contains(speed)) 'speed': speed,
    });
  }
}
