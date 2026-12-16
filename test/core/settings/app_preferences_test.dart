import 'dart:convert';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mediabrah/core/settings/app_preferences.dart';

void main() {
  late Directory temp;

  setUp(() {
    temp = Directory.systemTemp.createTempSync('mediabrah-prefs-');
    AppPreferencesStore.fileOverride = File('${temp.path}/settings.json');
  });

  tearDown(() {
    AppPreferencesStore.fileOverride = null;
    temp.deleteSync(recursive: true);
  });

  test('writes atomically and reloads saved preferences', () async {
    await AppPreferencesStore.write(
      const AppPreferences(
        downloadDirectory: '/storage/tape',
        autoCleanDays: 30,
        autoCleanKeepFavorites: false,
        biometricsEnabled: true,
        legalAccepted: true,
      ),
    );

    expect(temp.listSync().map((entry) => entry.uri.pathSegments.last), [
      'settings.json',
    ]);
    final stored = jsonDecode(
      AppPreferencesStore.fileOverride!.readAsStringSync(),
    );
    expect(stored, containsPair('downloadDirectory', '/storage/tape'));

    final reloaded = AppPreferencesStore.read();
    expect(reloaded.downloadDirectory, '/storage/tape');
    expect(reloaded.autoCleanDays, 30);
    expect(reloaded.autoCleanKeepFavorites, isFalse);
    expect(reloaded.biometricsEnabled, isTrue);
    expect(reloaded.legalAccepted, isTrue);
  });

  test('malformed settings fall back to defaults', () async {
    AppPreferencesStore.fileOverride!.writeAsStringSync('{broken');
    final preferences = AppPreferencesStore.read();
    expect(preferences.downloadDirectory, isNull);
    expect(preferences.autoCleanDays, 0);
    expect(preferences.legalAccepted, isFalse);
  });

  test('notifier reverts and surfaces failed writes', () async {
    final blocked = Directory(AppPreferencesStore.fileOverride!.path)
      ..createSync();
    final container = ProviderContainer.test();
    final notifier = container.read(appPreferencesProvider.notifier);
    expect(container.read(appPreferencesProvider).autoCleanDays, 0);

    await expectLater(notifier.setAutoCleanDays(14), throwsA(anything));
    expect(container.read(appPreferencesProvider).autoCleanDays, 0);

    await expectLater(notifier.acceptLegalNotice(), throwsA(anything));
    expect(container.read(appPreferencesProvider).legalAccepted, isFalse);
    expect(blocked.existsSync(), isTrue);
  });
}
