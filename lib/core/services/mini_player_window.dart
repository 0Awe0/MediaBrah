import 'dart:io';
import 'dart:ui';

import 'package:window_manager/window_manager.dart';

/// Shrinks the whole app window into a small always-on-top player on Windows.
/// The previous size, position and always-on-top flag are restored on exit.
abstract final class MiniPlayerWindow {
  static bool _active = false;
  static Size? _size;
  static Offset? _position;
  static bool _alwaysOnTop = false;

  static bool get isActive => _active;

  static Future<void> enter() async {
    if (!Platform.isWindows || _active) return;
    try {
      _size = await windowManager.getSize();
      _position = await windowManager.getPosition();
      _alwaysOnTop = await windowManager.isAlwaysOnTop();
      await windowManager.setAlwaysOnTop(true);
      await windowManager.setMinimumSize(const Size(320, 260));
      await windowManager.setSize(const Size(380, 320));
      await windowManager.center();
      _active = true;
    } catch (_) {}
  }

  static Future<void> exit() async {
    if (!_active) return;
    try {
      await windowManager.setAlwaysOnTop(_alwaysOnTop);
      if (_size != null) {
        await windowManager.setMinimumSize(const Size(320, 260));
        await windowManager.setSize(_size!);
      }
      if (_position != null) {
        await windowManager.setPosition(_position!);
      }
    } catch (_) {}
    _active = false;
  }
}
