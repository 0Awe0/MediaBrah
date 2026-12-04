import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../storage/storage_paths.dart';

/// Small, persisted preferences that are shared by downloads and the storage
/// manager. They live in `settings.json` next to the library index.
class AppPreferences {
  const AppPreferences({
    this.downloadDirectory,
    this.autoCleanDays = 0,
    this.autoCleanKeepFavorites = true,
    this.biometricsEnabled = false,
    this.legalAccepted = false,
  });

  final String? downloadDirectory;

  /// 0 disables auto-clean.
  final int autoCleanDays;
  final bool autoCleanKeepFavorites;
  final bool biometricsEnabled;

  /// Whether the first-launch legal and safety notice has been acknowledged.
  final bool legalAccepted;

  AppPreferences copyWith({
    String? downloadDirectory,
    bool clearDownloadDirectory = false,
    int? autoCleanDays,
    bool? autoCleanKeepFavorites,
    bool? biometricsEnabled,
    bool? legalAccepted,
  }) {
    return AppPreferences(
      downloadDirectory: clearDownloadDirectory
          ? null
          : (downloadDirectory ?? this.downloadDirectory),
      autoCleanDays: autoCleanDays ?? this.autoCleanDays,
      autoCleanKeepFavorites:
          autoCleanKeepFavorites ?? this.autoCleanKeepFavorites,
      biometricsEnabled: biometricsEnabled ?? this.biometricsEnabled,
      legalAccepted: legalAccepted ?? this.legalAccepted,
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
    'downloadDirectory': downloadDirectory,
    'autoCleanDays': autoCleanDays,
    'autoCleanKeepFavorites': autoCleanKeepFavorites,
    'biometricsEnabled': biometricsEnabled,
    'legalAccepted': legalAccepted,
  };

  factory AppPreferences.fromJson(Map<String, dynamic> json) {
    return AppPreferences(
      downloadDirectory: json['downloadDirectory'] as String?,
      autoCleanDays: (json['autoCleanDays'] as num?)?.toInt() ?? 0,
      autoCleanKeepFavorites: json['autoCleanKeepFavorites'] as bool? ?? true,
      biometricsEnabled: json['biometricsEnabled'] as bool? ?? false,
      legalAccepted: json['legalAccepted'] as bool? ?? false,
    );
  }
}

/// Synchronous read/write so providers can hydrate during `build`, mirroring
/// how the library and app lock already load their JSON.
abstract final class AppPreferencesStore {
  static File get _file =>
      File(p.join(StoragePaths.appDataDirSync().path, 'settings.json'));

  static AppPreferences read() {
    try {
      final file = _file;
      if (!file.existsSync()) return const AppPreferences();
      final decoded = jsonDecode(file.readAsStringSync());
      if (decoded is Map<String, dynamic>) {
        return AppPreferences.fromJson(decoded);
      }
    } catch (_) {}
    return const AppPreferences();
  }

  static Future<void> write(AppPreferences preferences) async {
    try {
      final file = _file;
      if (!file.parent.existsSync()) {
        await file.parent.create(recursive: true);
      }
      await file.writeAsString(jsonEncode(preferences.toJson()));
    } catch (_) {}
  }
}

class AppPreferencesNotifier extends Notifier<AppPreferences> {
  @override
  AppPreferences build() => AppPreferencesStore.read();

  Future<void> setDownloadDirectory(String? path) async {
    final trimmed = path?.trim();
    final next = (trimmed == null || trimmed.isEmpty)
        ? state.copyWith(clearDownloadDirectory: true)
        : state.copyWith(downloadDirectory: trimmed);
    state = next;
    await AppPreferencesStore.write(next);
  }

  Future<void> setAutoCleanDays(int days) async {
    state = state.copyWith(autoCleanDays: days < 0 ? 0 : days);
    await AppPreferencesStore.write(state);
  }

  Future<void> setAutoCleanKeepFavorites(bool value) async {
    state = state.copyWith(autoCleanKeepFavorites: value);
    await AppPreferencesStore.write(state);
  }

  Future<void> setBiometricsEnabled(bool value) async {
    state = state.copyWith(biometricsEnabled: value);
    await AppPreferencesStore.write(state);
  }

  Future<void> acceptLegalNotice() async {
    if (state.legalAccepted) return;
    state = state.copyWith(legalAccepted: true);
    await AppPreferencesStore.write(state);
  }
}

final appPreferencesProvider =
    NotifierProvider<AppPreferencesNotifier, AppPreferences>(
      AppPreferencesNotifier.new,
    );
