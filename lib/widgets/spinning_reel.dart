import 'package:material_ui/material_ui.dart';

import '../core/theme/cassette_theme.dart';

/// A small cassette reel that spins while [spinning] is true and stops (with
/// a gentle settle) when it is false. Respects reduce-motion.
class SpinningReel extends StatefulWidget {
  const SpinningReel({
    super.key,
    this.spinning = true,
    this.size = 24,
    this.color,
  });

  final bool spinning;
  final double size;
  final Color? color;

  @override
  State<SpinningReel> createState() => _SpinningReelState();
}

class _SpinningReelState extends State<SpinningReel>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 900),
    );
    if (widget.spinning) _controller.repeat();
  }

  @override
  void didUpdateWidget(covariant SpinningReel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.spinning && !_controller.isAnimating) {
      _controller.repeat();
    } else if (!widget.spinning && _controller.isAnimating) {
      _controller.stop();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.cassette;
    final reduceMotion = MediaQuery.of(context).accessibleNavigation;
    if (reduceMotion) {
      return Icon(
        Icons.album_rounded,
        size: widget.size,
        color: widget.color ?? c.accent,
      );
    }
    return RotationTransition(
      turns: _controller,
      child: Icon(
        Icons.album_rounded,
        size: widget.size,
        color: widget.color ?? c.accent,
      ),
    );
  }
}
