import 'dart:io';

import 'package:flutter/services.dart';

/// Thin bridge to the Android host activity for features that need the
/// platform window: fullscreen, picture-in-picture and screen brightness.
/// Calls are best-effort so desktop and tests never throw.
abstract final class NativeVideo {
  static const MethodChannel _channel = MethodChannel('mediabrah/native');

  static bool get supportsPip => Platform.isAndroid;

  static Future<bool> enterPip() async {
    if (!Platform.isAndroid) return false;
    try {
      final result = await _channel.invokeMethod<bool>('enterPip');
      return result ?? false;
    } catch (_) {
      return false;
    }
  }

  static Future<void> setFullscreen(
    bool enabled, {
    required bool landscape,
  }) async {
    try {
      await _channel.invokeMethod<void>('setFullscreen', {
        'enabled': enabled,
        'landscape': landscape,
      });
    } catch (_) {}
  }

  /// [value] is 0.01–1.0, or a negative number to restore the system level.
  static Future<void> setBrightness(double value) async {
    if (!Platform.isAndroid) return;
    try {
      await _channel.invokeMethod<void>('setBrightness', {'value': value});
    } catch (_) {}
  }
}
