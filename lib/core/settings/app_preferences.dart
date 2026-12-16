import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:flutter/foundation.dart' show visibleForTesting;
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
  @visibleForTesting
  static File? fileOverride;

  static File get _file =>
      fileOverride ??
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

  static Future<void> _pendingWrite = Future<void>.value();

  static Future<void> write(AppPreferences preferences) {
    final encoded = jsonEncode(preferences.toJson());
    final result = _pendingWrite.then((_) async {
      final file = _file;
      if (!await file.parent.exists()) {
        await file.parent.create(recursive: true);
      }
      final stage = await file.parent.createTemp('.settings-');
      try {
        final staged = File(p.join(stage.path, 'settings.json'));
        await staged.writeAsString(encoded, flush: true);
        await staged.rename(file.path);
      } finally {
        if (await stage.exists()) await stage.delete(recursive: true);
      }
    });
    _pendingWrite = result.then<void>((_) {}, onError: (Object _) {});
    return result;
  }
}

class AppPreferencesNotifier extends Notifier<AppPreferences> {
  @override
  AppPreferences build() => AppPreferencesStore.read();

  Future<void> _save(AppPreferences next) async {
    final previous = state;
    state = next;
    try {
      await AppPreferencesStore.write(next);
    } catch (_) {
      if (identical(state, next)) state = previous;
      rethrow;
    }
  }

  Future<void> setDownloadDirectory(String? path) {
    final trimmed = path?.trim();
    final next = (trimmed == null || trimmed.isEmpty)
        ? state.copyWith(clearDownloadDirectory: true)
        : state.copyWith(downloadDirectory: trimmed);
    return _save(next);
  }

  Future<void> setAutoCleanDays(int days) {
    return _save(state.copyWith(autoCleanDays: days < 0 ? 0 : days));
  }

  Future<void> setAutoCleanKeepFavorites(bool value) {
    return _save(state.copyWith(autoCleanKeepFavorites: value));
  }

  Future<void> setBiometricsEnabled(bool value) {
    return _save(state.copyWith(biometricsEnabled: value));
  }

  Future<void> acceptLegalNotice() async {
    if (state.legalAccepted) return;
    await _save(state.copyWith(legalAccepted: true));
  }
}

final appPreferencesProvider =
    NotifierProvider<AppPreferencesNotifier, AppPreferences>(
      AppPreferencesNotifier.new,
    );
