import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:mediabrah/core/settings/player_preferences.dart';
import 'package:mediabrah/core/settings/ui_preferences.dart';

void main() {
  late Directory directory;
  late File file;

  setUp(() {
    directory = Directory.systemTemp.createTempSync('player-preferences-');
    file = File('${directory.path}/settings.json');
  });
  tearDown(() => directory.deleteSync(recursive: true));

  test('independent screens merge choices and restore after restart', () {
    final video = PlayerPreferences(store: UiPreferences(file: file));
    final music = PlayerPreferences(store: UiPreferences(file: file));
    video.saveVideo(speed: 1.5, volume: 0.4);
    music.saveMusic(shuffle: true, repeat: 'all');
    video.saveVideo(fit: 'cover');
    final restored = PlayerPreferences(store: UiPreferences(file: file));
    expect(restored.speed, 1.5);
    expect(restored.volume, 0.4);
    expect(restored.fit, 'cover');
    expect(restored.shuffle, isTrue);
    expect(restored.repeat, 'all');
    music.saveMusic(repeat: 'one');
    expect(restored.shuffle, isTrue);
    expect(restored.repeat, 'one');

    music.saveMusic(speed: 1.25);
    video.saveVideo(speed: 1.5);
    music.saveMusic(speed: 3);
    final independent = PlayerPreferences(store: UiPreferences(file: file));
    expect(independent.musicSpeed, 1.25);
    expect(independent.speed, 1.5);
  });

  test('missing and malformed values restore safe defaults', () {
    final store = UiPreferences(file: file);
    final preferences = PlayerPreferences(store: store);
    expect(preferences.speed, 1);
    expect(preferences.volume, 1);
    expect(preferences.fit, 'contain');
    expect(preferences.shuffle, isFalse);
    expect(preferences.repeat, 'off');
    store.write('videoPlayer', {'speed': -1, 'volume': 9, 'fit': 'unknown'});
    store.write('musicPlayer', {'shuffle': 'true', 'repeat': 99});
    expect(preferences.speed, 1);
    expect(preferences.volume, 1);
    expect(preferences.fit, 'contain');
    expect(preferences.shuffle, isFalse);
    expect(preferences.repeat, 'off');
    store.write('musicPlayer', {'speed': 3});
    expect(preferences.musicSpeed, 1);
    file.writeAsStringSync('broken json');
    expect(preferences.speed, 1);
    preferences.saveMusic(shuffle: true);
    expect(preferences.shuffle, isTrue);
  });
}
