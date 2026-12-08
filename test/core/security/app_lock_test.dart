import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mediabrah/core/security/app_lock.dart';

void main() {
  late Directory folder;
  late File file;
  late DateTime now;

  AppLock openLock() => AppLock(file: file, clock: () => now);

  setUp(() async {
    folder = await Directory.systemTemp.createTemp('mediabrah-lock-test-');
    file = File('${folder.path}${Platform.pathSeparator}app_lock.json');
    now = DateTime.utc(2026, 12, 8);
  });

  tearDown(() => folder.delete(recursive: true));

  test('PIN retry limit survives restart and legacy PINs migrate', () async {
    const pin = '1234';
    const salt = 'legacy-salt';
    final hash = sha256.convert(utf8.encode('$salt::$pin')).toString();
    await file.writeAsString(
      jsonEncode({'enabled': true, 'salt': salt, 'hash': hash}),
    );

    final lock = openLock();
    final attempts = await Future.wait([
      for (var i = 0; i < 5; i++) lock.verify('0000'),
    ]);
    expect(attempts.every((attempt) => !attempt.matched), isTrue);
    expect(attempts.last.retryAfter, const Duration(seconds: 30));
    final reopened = openLock();
    final delayed = await reopened.verify(pin);
    expect(delayed.matched, isFalse);
    expect(delayed.retryAfter, const Duration(seconds: 30));

    now = now.add(const Duration(seconds: 30));
    expect((await reopened.verify(pin)).matched, isTrue);
    final stored =
        jsonDecode(await file.readAsString()) as Map<String, dynamic>;
    expect(stored['algorithm'], 'pbkdf2-sha256');
    expect(base64Url.decode(stored['salt'] as String), hasLength(16));
    expect(stored['hash'], isNot(hash));
    expect(stored.containsKey('failedAttempts'), isFalse);
    expect((await openLock().verify(pin)).matched, isTrue);
    expect((await openLock().verify('0000')).retryAfter, Duration.zero);
    expect(await reopened.isEnabled(), isTrue);
  });

  test('setting a PIN creates a new random salt and can be disabled', () async {
    final lock = openLock();
    await lock.setPin('1234');
    final first = jsonDecode(await file.readAsString()) as Map<String, dynamic>;
    await lock.setPin('1234');
    final second =
        jsonDecode(await file.readAsString()) as Map<String, dynamic>;
    expect(second['algorithm'], 'pbkdf2-sha256');
    expect(second['salt'], isNot(first['salt']));
    expect(second['hash'], isNot(first['hash']));
    await lock.disable();
    expect(await lock.isEnabled(), isFalse);
    expect((await lock.verify('1234')).matched, isFalse);
  });
}
