import 'ui_preferences.dart';

class EqualizerPreferences {
  EqualizerPreferences({this.preset = 'Flat', this.gains = const {}});

  final String preset;
  final Map<String, double> gains;

  factory EqualizerPreferences.load() {
    final saved = UiPreferences().read('equalizer');
    final raw = saved['gains'];
    return EqualizerPreferences(
      preset: saved['preset'] is String ? saved['preset'] as String : 'Flat',
      gains: {
        if (raw is Map)
          for (final entry in raw.entries)
            if (entry.key is String &&
                entry.value is num &&
                (entry.value as num).isFinite)
              entry.key as String: (entry.value as num).toDouble(),
      },
    );
  }

  void save() =>
      UiPreferences().write('equalizer', {'preset': preset, 'gains': gains});

  double gainFor(double frequency, double min, double max) =>
      (gains[frequency.toStringAsFixed(0)] ?? curve(preset, frequency)).clamp(
        min,
        max,
      );

  static double curve(String preset, double frequency) => switch (preset) {
    'Bass' => frequency < 250 ? 7 : (frequency < 1000 ? 3 : 0),
    'Vocal' => frequency >= 500 && frequency <= 4000 ? 5 : -1,
    'Treble' => frequency > 4000 ? 7 : (frequency > 2000 ? 3 : 0),
    'Loudness' => frequency < 150 ? 6 : (frequency > 6000 ? 5 : -1),
    _ => 0,
  };
}
