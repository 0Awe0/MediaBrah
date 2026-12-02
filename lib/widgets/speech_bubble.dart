import 'package:material_ui/material_ui.dart';

import '../core/theme/cassette_theme.dart';
import '../core/theme/cassette_tokens.dart';
import 'mascot_badge.dart';

/// The mascot's speech bubble, used as the home-screen guide and in empty
/// states. The tail is a clipped corner rather than a drawn triangle so it
/// stays crisp at every text scale.
class SpeechBubble extends StatelessWidget {
  const SpeechBubble({
    super.key,
    required this.message,
    this.trailing,
    this.mascotSize = 44,
    this.showMascot = true,
    this.mood = MascotMood.happy,
  });

  final String message;
  final Widget? trailing;
  final double mascotSize;
  final bool showMascot;
  final MascotMood mood;

  @override
  Widget build(BuildContext context) {
    final c = context.cassette;

    final bubble = Container(
      padding: const EdgeInsets.symmetric(
        horizontal: CassetteSpace.md,
        vertical: CassetteSpace.sm + 2,
      ),
      decoration: BoxDecoration(
        color: c.surface,
        borderRadius: const BorderRadius.only(
          topLeft: Radius.circular(CassetteRadii.lg),
          topRight: Radius.circular(CassetteRadii.lg),
          bottomRight: Radius.circular(CassetteRadii.lg),
          bottomLeft: Radius.circular(CassetteRadii.xs / 2),
        ),
        border: Border.all(color: c.outline, width: CassetteStroke.regular),
      ),
      child: Row(
        children: [
          Expanded(
            child: Text(message, style: Theme.of(context).textTheme.titleSmall),
          ),
          if (trailing != null) ...[
            const SizedBox(width: CassetteSpace.sm),
            trailing!,
          ],
        ],
      ),
    );

    if (!showMascot) return bubble;

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        MascotBadge(size: mascotSize, mood: mood),
        const SizedBox(width: CassetteSpace.sm),
        Expanded(child: bubble),
      ],
    );
  }
}
