import 'dart:async';

import 'package:flutter/services.dart';

typedef MediaButtonHandler = void Function(String button);
typedef MediaSeekHandler = void Function(Duration position);

/// Publishes the desktop deck to the Windows System Media Transport Controls
/// (media flyout, hardware media keys and lock-screen style overlay).
///
/// Calls are best-effort: unsupported builds and transient channel failures
/// must never interrupt playback.
class WindowsMediaControls {
  WindowsMediaControls({MethodChannel? channel, this.onButton, this.onSeek})
    : _channel = channel ?? const MethodChannel(_channelName) {
    _channel.setMethodCallHandler(_handleCall);
  }

  static const String _channelName = 'mediabrah/smtc';

  final MethodChannel _channel;
  MediaButtonHandler? onButton;
  MediaSeekHandler? onSeek;

  Future<void> update({
    required String title,
    String? artist,
    String? album,
    String? thumbnail,
    required Duration duration,
    required Duration position,
    required bool playing,
    required bool canNext,
    required bool canPrevious,
  }) async {
    try {
      await _channel.invokeMethod<void>('update', <String, Object>{
        'title': title,
        'artist': artist ?? '',
        'album': album ?? 'MediaBrah',
        'thumbnail': thumbnail ?? '',
        'durationMs': duration.inMilliseconds,
        'positionMs': position.inMilliseconds,
        'playing': playing,
        'canNext': canNext,
        'canPrevious': canPrevious,
      });
    } catch (_) {
      // Media controls are optional.
    }
  }

  Future<void> clear() async {
    try {
      await _channel.invokeMethod<void>('clear');
    } catch (_) {
      // Media controls are optional.
    }
  }

  Future<dynamic> _handleCall(MethodCall call) async {
    if (call.method == 'button' && call.arguments is String) {
      onButton?.call(call.arguments as String);
    } else if (call.method == 'seek' && call.arguments is num) {
      onSeek?.call(Duration(milliseconds: (call.arguments as num).round()));
    }
    return null;
  }

  void dispose() {
    onButton = null;
    onSeek = null;
    _channel.setMethodCallHandler(null);
    unawaited(clear());
  }
}
