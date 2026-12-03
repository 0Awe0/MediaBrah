import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:mediabrah/core/settings/ui_preferences.dart';

Future<void> testExecutable(FutureOr<void> Function() testMain) async {
  late Directory settings;
  setUp(() {
    settings = Directory.systemTemp.createTempSync('mediabrah-ui-test-');
    UiPreferences.fileOverride = File('${settings.path}/ui-settings.json');
  });
  tearDown(() {
    UiPreferences.fileOverride = null;
    settings.deleteSync(recursive: true);
  });
  await testMain();
}
