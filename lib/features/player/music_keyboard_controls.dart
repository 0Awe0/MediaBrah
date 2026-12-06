import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'player_keyboard_surface.dart';

class MusicKeyboardControls extends StatelessWidget {
  const MusicKeyboardControls({
    super.key,
    required this.child,
    required this.enabled,
    required this.onTogglePlay,
    required this.onSeek,
    this.onNext,
    this.onPrevious,
  });

  final Widget child;
  final bool enabled;
  final VoidCallback onTogglePlay;
  final ValueChanged<Duration> onSeek;
  final VoidCallback? onNext;
  final VoidCallback? onPrevious;

  @override
  Widget build(BuildContext context) => PlayerKeyboardSurface(
    onRevealControls: () {},
    onKey: (key) {
      if (!enabled) return false;
      if (key == LogicalKeyboardKey.space) {
        onTogglePlay();
      } else if (key == LogicalKeyboardKey.arrowLeft) {
        onSeek(const Duration(seconds: -10));
      } else if (key == LogicalKeyboardKey.arrowRight) {
        onSeek(const Duration(seconds: 10));
      } else if (key == LogicalKeyboardKey.keyN && onNext != null) {
        onNext!();
      } else if (key == LogicalKeyboardKey.keyP && onPrevious != null) {
        onPrevious!();
      } else {
        return false;
      }
      return true;
    },
    child: child,
  );
}
