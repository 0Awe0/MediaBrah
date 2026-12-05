import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

/// Owns focus for player shortcuts without stealing it on playback rebuilds.
/// Focused controls keep their normal Space/arrow/text-editing behavior.
class PlayerKeyboardSurface extends StatefulWidget {
  const PlayerKeyboardSurface({
    super.key,
    required this.child,
    required this.onKey,
    required this.onRevealControls,
  });

  final Widget child;
  final bool Function(LogicalKeyboardKey key) onKey;
  final VoidCallback onRevealControls;

  @override
  State<PlayerKeyboardSurface> createState() => _PlayerKeyboardSurfaceState();
}

class _PlayerKeyboardSurfaceState extends State<PlayerKeyboardSurface> {
  final _focus = FocusNode(debugLabel: 'Player shortcuts');

  @override
  void dispose() {
    _focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Focus(
    focusNode: _focus,
    autofocus: true,
    onKeyEvent: (node, event) {
      if (event is! KeyDownEvent) return KeyEventResult.ignored;
      if (event.logicalKey == LogicalKeyboardKey.tab) {
        widget.onRevealControls();
      }
      if (!node.hasPrimaryFocus ||
          HardwareKeyboard.instance.isControlPressed ||
          HardwareKeyboard.instance.isAltPressed ||
          HardwareKeyboard.instance.isMetaPressed) {
        return KeyEventResult.ignored;
      }
      return widget.onKey(event.logicalKey)
          ? KeyEventResult.handled
          : KeyEventResult.ignored;
    },
    child: widget.child,
  );
}
