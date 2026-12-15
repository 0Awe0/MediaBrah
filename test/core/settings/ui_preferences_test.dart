import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mediabrah/core/settings/ui_preferences.dart';
import 'package:mediabrah/core/theme/theme_settings.dart';

void main() {
  late Directory directory;
  late File file;

  setUp(() {
    directory = Directory.systemTemp.createTempSync('mediabrah-preferences-');
    file = File('${directory.path}/nested/settings.json');
  });
  tearDown(() => directory.deleteSync(recursive: true));

  test('theme provider restores settings after a simulated restart', () {
    final first = ProviderContainer();
    final notifier = first.read(themeSettingsProvider.notifier);
    notifier.setMode(CassetteThemeMode.amoled);
    notifier.setSoundsEnabled(false);
    notifier.setReduceMotion(true);
    notifier.setTextSize(CassetteTextSize.large);
    notifier.setDensity(CassetteDensity.compact);
    first.dispose();

    final restarted = ProviderContainer();
    addTearDown(restarted.dispose);
    final restored = restarted.read(themeSettingsProvider);
    expect(restored.mode, CassetteThemeMode.amoled);
    expect(restored.soundsEnabled, false);
    expect(restored.reduceMotion, true);
    expect(restored.textSize, CassetteTextSize.large);
    expect(restored.density, CassetteDensity.compact);
  });

  test('unknown or damaged appearance values fall back to defaults', () {
    UiPreferences().write('theme', {
      'textSize': 'gigantic',
      'density': 'airy',
      'mode': 'sepia',
    });
    final container = ProviderContainer();
    addTearDown(container.dispose);
    final settings = container.read(themeSettingsProvider);
    expect(settings.textSize, CassetteTextSize.standard);
    expect(settings.density, CassetteDensity.comfortable);
    expect(settings.mode, CassetteThemeMode.system);
  });

  test(
    'restores choices across store instances without losing other sections',
    () {
      UiPreferences(file: file).write('theme', {
        'mode': 'amoled',
        'accent': 0xff123456,
        'soundsEnabled': false,
      });
      UiPreferences(file: file)
          .write('library', {'view': 'list', 'sort': 'name', 'tab': 4});
      UiPreferences(file: file)
          .write('downloads', {'wifiOnly': false, 'maxConcurrent': 3});
      final restored = UiPreferences(file: file);
      expect(restored.read('theme')['mode'], 'amoled');
      expect(restored.read('theme')['soundsEnabled'], false);
      expect(restored.read('library')['tab'], 4);
      expect(restored.read('library')['view'], 'list');
      expect(restored.read('downloads')['maxConcurrent'], 3);
    },
  );

  test('missing and damaged files recover on the next save', () {
    final store = UiPreferences(file: file);
    expect(store.read('theme'), isEmpty);
    file.parent.createSync(recursive: true);
    file.writeAsStringSync('{broken');
    expect(store.read('library'), isEmpty);
    store.write('library', {'view': 'grid'});
    expect(UiPreferences(file: file).read('library')['view'], 'grid');
  });
}
