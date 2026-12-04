import 'package:flutter_test/flutter_test.dart';
import 'package:mediabrah/core/settings/app_preferences.dart';

void main() {
  test('preferences round-trip through JSON', () {
    const prefs = AppPreferences(
      downloadDirectory: '/tapes',
      autoCleanDays: 30,
      autoCleanKeepFavorites: false,
      biometricsEnabled: true,
      legalAccepted: true,
    );

    final decoded = AppPreferences.fromJson(prefs.toJson());

    expect(decoded.downloadDirectory, '/tapes');
    expect(decoded.autoCleanDays, 30);
    expect(decoded.autoCleanKeepFavorites, isFalse);
    expect(decoded.biometricsEnabled, isTrue);
    expect(decoded.legalAccepted, isTrue);
  });

  test('older settings files default biometrics off', () {
    final decoded = AppPreferences.fromJson({'autoCleanDays': 7});

    expect(decoded.biometricsEnabled, isFalse);
    expect(decoded.autoCleanKeepFavorites, isTrue);
    expect(decoded.autoCleanDays, 7);
    expect(decoded.legalAccepted, isFalse);
  });

  test('copyWith can clear the download folder', () {
    const prefs = AppPreferences(downloadDirectory: '/tapes');
    expect(
      prefs.copyWith(clearDownloadDirectory: true).downloadDirectory,
      null,
    );
  });
}
