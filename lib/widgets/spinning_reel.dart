import 'package:material_ui/material_ui.dart';

import '../core/theme/cassette_theme.dart';
import '../core/theme/cassette_tokens.dart';

/// A small cassette reel that spins while active unless motion is reduced.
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
  bool _reduceMotion = false;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: CassetteMotion.reelSpin,
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _reduceMotion = CassetteMotion.reduced(context);
    _syncAnimation();
  }

  @override
  void didUpdateWidget(covariant SpinningReel oldWidget) {
    super.didUpdateWidget(oldWidget);
    _syncAnimation();
  }

  void _syncAnimation() {
    final animate = widget.spinning && !_reduceMotion;
    if (animate && !_controller.isAnimating) _controller.repeat();
    if (!animate && _controller.isAnimating) _controller.stop();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.cassette;
    if (_reduceMotion) {
      return Icon(
        Icons.album_rounded,
        size: widget.size,
        color: widget.color ?? c.accent,
      );
    }
    return RepaintBoundary(
      child: RotationTransition(
        turns: _controller,
        child: Icon(
          Icons.album_rounded,
          size: widget.size,
          color: widget.color ?? c.accent,
        ),
      ),
    );
  }
}
