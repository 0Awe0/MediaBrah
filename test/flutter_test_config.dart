import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:mediabrah/core/settings/ui_preferences.dart';
import 'package:mediabrah/features/legal/legal_notice_gate.dart';

Future<void> testExecutable(FutureOr<void> Function() testMain) async {
  late Directory settings;
  setUp(() {
    settings = Directory.systemTemp.createTempSync('mediabrah-ui-test-');
    UiPreferences.fileOverride = File('${settings.path}/ui-settings.json');
    LegalNoticeGate.acceptedOverride = true;
  });
  tearDown(() {
    UiPreferences.fileOverride = null;
    LegalNoticeGate.acceptedOverride = null;
    settings.deleteSync(recursive: true);
  });
  await testMain();
}
