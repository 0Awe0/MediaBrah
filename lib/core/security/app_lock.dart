import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:cryptography/cryptography.dart' as cryptography;

import '../storage/storage_paths.dart';

class PinVerification {
  const PinVerification({
    this.matched = false,
    this.retryAfter = Duration.zero,
  });

  final bool matched;
  final Duration retryAfter;

  String get failureMessage {
    if (retryAfter == Duration.zero) return 'Wrong PIN, brah.';
    final seconds = (retryAfter.inMilliseconds / 1000).ceil();
    return 'Too many attempts. Try again in ${seconds}s.';
  }
}

/// A PIN-based app lock, shared by the lock screen and the vault picker.
class AppLock {
  AppLock({File? file, DateTime Function()? clock})
    : _fileOverride = file,
      _clock = clock ?? DateTime.now;

  static final AppLock instance = AppLock();
  static const _algorithm = 'pbkdf2-sha256';
  static const _iterations = 600000;
  static const _maxRetry = Duration(minutes: 5);
  static final _random = Random.secure();

  final File? _fileOverride;
  final DateTime Function() _clock;
  Future<void> _pending = Future<void>.value();

  File get _file =>
      _fileOverride ??
      File('${StoragePaths.appDataDirSync().path}/app_lock.json');

  Future<T> _serialize<T>(Future<T> Function() action) {
    final next = _pending.then((_) => action());
    _pending = next.then<void>((_) {}, onError: (Object _) {});
    return next;
  }

  Future<Map<String, dynamic>> _read(File file) async {
    try {
      return jsonDecode(await file.readAsString()) as Map<String, dynamic>;
    } on FormatException {
      return <String, dynamic>{};
    } on TypeError {
      return <String, dynamic>{};
    } on FileSystemException {
      if (await file.exists()) rethrow;
      return <String, dynamic>{};
    }
  }

  Future<void> _write(File file, Map<String, dynamic> data) async {
    final stage = await file.parent.createTemp('.app-lock-');
    try {
      final staged = File(
        '${stage.path}${Platform.pathSeparator}app_lock.json',
      );
      await staged.writeAsString(jsonEncode(data), flush: true);
      await staged.rename(file.path);
    } finally {
      await stage.delete(recursive: true);
    }
  }

  bool isEnabledSync() {
    try {
      final data = jsonDecode(_file.readAsStringSync()) as Map<String, dynamic>;
      return data['enabled'] == true;
    } catch (_) {
      return false;
    }
  }

  Future<bool> isEnabled() async => isEnabledSync();

  Future<void> setPin(String pin) => _serialize(() async {
    await _write(_file, await _recordForPin(pin));
  });

  Future<void> disable() => _serialize(() async {
    final file = _file;
    if (await file.exists()) await file.delete();
  });

  Future<PinVerification> verify(String pin) => _serialize(() async {
    final file = _file;
    final data = await _read(file);
    final salt = data['salt'];
    final hash = data['hash'];
    if (data['enabled'] != true || salt is! String || hash is! String) {
      return const PinVerification();
    }
    final now = _clock().millisecondsSinceEpoch;
    final nextAttempt = data['retryAt'];
    if (nextAttempt is int && nextAttempt > now) {
      return PinVerification(
        retryAfter: Duration(
          milliseconds: min(nextAttempt - now, _maxRetry.inMilliseconds),
        ),
      );
    }
    final algorithm = data['algorithm'];
    final legacy = algorithm == null;
    if (!legacy && algorithm != _algorithm) return const PinVerification();
    final candidate = legacy
        ? sha256.convert(utf8.encode('$salt::$pin')).toString()
        : await _derive(pin, salt);
    if (_equalHash(hash, candidate)) {
      if (legacy) {
        // Upgrade existing locks on a successful PIN entry.
        await _write(file, await _recordForPin(pin));
      } else if (data.remove('failedAttempts') != null) {
        data.remove('retryAt');
        await _write(file, data);
      }
      return const PinVerification(matched: true);
    }

    final previous = data['failedAttempts'];
    final failures = previous is int ? previous.clamp(0, 9) + 1 : 1;
    final retry = failures < 5
        ? Duration.zero
        : Duration(seconds: min(30 << (failures - 5), _maxRetry.inSeconds));
    data['failedAttempts'] = failures;
    data['retryAt'] = _clock().millisecondsSinceEpoch + retry.inMilliseconds;
    await _write(file, data);
    return PinVerification(retryAfter: retry);
  });

  static Future<Map<String, dynamic>> _recordForPin(String pin) async {
    final salt = base64Url.encode(
      List.generate(16, (_) => _random.nextInt(256)),
    );
    return {
      'enabled': true,
      'algorithm': _algorithm,
      'salt': salt,
      'hash': await _derive(pin, salt),
    };
  }

  static Future<String> _derive(String pin, String salt) =>
      Isolate.run(() async {
        final algorithm = cryptography.Pbkdf2(
          macAlgorithm: cryptography.Hmac.sha256(),
          iterations: _iterations,
          bits: 256,
        );
        final key = await algorithm.deriveKey(
          secretKey: cryptography.SecretKey(utf8.encode(pin)),
          nonce: base64Url.decode(salt),
        );
        return base64Url.encode(await key.extractBytes());
      });

  static bool _equalHash(String expected, String candidate) {
    if (expected.length != candidate.length) return false;
    var difference = 0;
    for (var i = 0; i < expected.length; i++) {
      difference |= expected.codeUnitAt(i) ^ candidate.codeUnitAt(i);
    }
    return difference == 0;
  }
}
