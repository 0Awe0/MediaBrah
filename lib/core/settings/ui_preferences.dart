import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart' show visibleForTesting;

import '../storage/storage_paths.dart';

/// Namespaced UI settings. Merge synchronously so independent providers cannot
/// overwrite each other's latest choices.
class UiPreferences {
  @visibleForTesting
  static File? fileOverride;

  UiPreferences({File? file})
    : file =
          file ??
          fileOverride ??
          File('${StoragePaths.appDataDirSync().path}/ui-settings.json');

  final File file;

  Map<String, dynamic> _read() {
    try {
      return Map<String, dynamic>.from(
        jsonDecode(file.readAsStringSync()) as Map,
      );
    } catch (_) {
      return {};
    }
  }

  Map<String, dynamic> read(String section) {
    final value = _read()[section];
    return value is Map ? Map<String, dynamic>.from(value) : {};
  }

  void write(String section, Map<String, dynamic> values) {
    final all = _read()..[section] = values;
    file.parent.createSync(recursive: true);
    file.writeAsStringSync(jsonEncode(all), flush: true);
  }
}
