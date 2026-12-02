import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';

import '../storage/storage_paths.dart';

/// A simple PIN-based app lock. Stores a salted hash of the PIN in a JSON
/// file so it works without platform channels (and is testable).
class AppLock {
  AppLock._();
  static final AppLock instance = AppLock._();

  Future<File> get _file async {
    final dir = StoragePaths.appDataDirSync();
    return File('${dir.path}/app_lock.json');
  }

  Future<Map<String, dynamic>> _read() async {
    final file = await _file;
    if (!file.existsSync()) return <String, dynamic>{};
    try {
      return jsonDecode(await file.readAsString()) as Map<String, dynamic>;
    } catch (_) {
      return <String, dynamic>{};
    }
  }

  Future<void> _write(Map<String, dynamic> data) async {
    final file = await _file;
    await file.writeAsString(jsonEncode(data));
  }

  bool isEnabledSync() {
    final dir = StoragePaths.appDataDirSync();
    final file = File('${dir.path}/app_lock.json');
    if (!file.existsSync()) return false;
    try {
      final data = jsonDecode(file.readAsStringSync()) as Map<String, dynamic>;
      return data['enabled'] == true;
    } catch (_) {
      return false;
    }
  }

  Future<bool> isEnabled() async => isEnabledSync();

  Future<void> setPin(String pin) async {
    final salt = _salt();
    final hash = _hash(pin, salt);
    await _write(<String, dynamic>{
      'enabled': true,
      'salt': salt,
      'hash': hash,
    });
  }

  Future<void> disable() async {
    final file = await _file;
    if (file.existsSync()) file.deleteSync();
  }

  Future<bool> verify(String pin) async {
    final data = await _read();
    final salt = data['salt'] as String?;
    final hash = data['hash'] as String?;
    if (salt == null || hash == null) return false;
    return _hash(pin, salt) == hash;
  }

  String _hash(String pin, String salt) {
    final bytes = utf8.encode('$salt::$pin');
    return sha256.convert(bytes).toString();
  }

  String _salt() {
    final now = DateTime.now().microsecondsSinceEpoch;
    return base64Url.encode(utf8.encode('$now-${now.hashCode}'));
  }
}
