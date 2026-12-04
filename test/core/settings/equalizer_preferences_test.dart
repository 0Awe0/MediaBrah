import 'package:flutter_test/flutter_test.dart';
import 'package:mediabrah/core/settings/equalizer_preferences.dart';
import 'package:mediabrah/core/settings/ui_preferences.dart';

void main() {
  test('custom gains restore by frequency and clamp to device limits', () {
    EqualizerPreferences(preset: 'Custom', gains: {'60': 7, '1000': -4}).save();
    final restored = EqualizerPreferences.load();
    expect(restored.preset, 'Custom');
    expect(restored.gainFor(60, -5, 5), 5);
    expect(restored.gainFor(1000, -3, 3), -3);
    expect(restored.gainFor(4000, -10, 10), 0);
  });

  test(
    'presets restore on different band layouts and malformed gains are ignored',
    () {
      EqualizerPreferences(preset: 'Bass', gains: {'60': 7}).save();
      expect(EqualizerPreferences.load().gainFor(100, -15, 15), 7);
      UiPreferences().write('equalizer', {
        'preset': 'Vocal',
        'gains': {'60': 'bad', '1000': 4},
      });
      final restored = EqualizerPreferences.load();
      expect(restored.gainFor(60, -15, 15), -1);
      expect(restored.gainFor(1000, -15, 15), 4);
      expect(restored.gainFor(2000, -15, 15), 5);
    },
  );
}
