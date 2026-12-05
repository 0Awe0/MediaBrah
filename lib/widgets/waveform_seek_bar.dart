import 'package:material_ui/material_ui.dart';

import '../core/theme/cassette_theme.dart';
import '../core/util/formatters.dart';

/// Decorative waveform-style progress, not sampled audio amplitudes.
/// A real Slider provides keyboard, touch and accessibility interactions.
class WaveformSeekBar extends StatefulWidget {
  const WaveformSeekBar({
    super.key,
    required this.position,
    required this.duration,
    required this.onSeek,
  });

  final Duration position;
  final Duration duration;
  final ValueChanged<Duration> onSeek;

  @override
  State<WaveformSeekBar> createState() => _WaveformSeekBarState();
}

class _WaveformSeekBarState extends State<WaveformSeekBar> {
  double? _dragPosition;

  @override
  Widget build(BuildContext context) {
    final c = context.cassette;
    final max = widget.duration.inMilliseconds.toDouble();
    final enabled = max > 0;
    final value = enabled
        ? (_dragPosition ?? widget.position.inMilliseconds.toDouble()).clamp(
            0.0,
            max,
          )
        : 0.0;
    return Semantics(
      label: 'Playback position',
      child: SizedBox(
        height: 48,
        child: Stack(
          alignment: Alignment.center,
          children: [
            Positioned.fill(
              left: 16,
              right: 16,
              child: ExcludeSemantics(
                child: CustomPaint(
                  painter: _WaveformPainter(
                    fraction: enabled ? value / max : 0,
                    active: c.accent,
                    inactive: c.inkMuted.withValues(alpha: 0.35),
                    rtl: Directionality.of(context) == TextDirection.rtl,
                  ),
                ),
              ),
            ),
            SliderTheme(
              data: SliderTheme.of(context).copyWith(
                activeTrackColor: Colors.transparent,
                inactiveTrackColor: Colors.transparent,
                disabledActiveTrackColor: Colors.transparent,
                disabledInactiveTrackColor: Colors.transparent,
                thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 8),
                overlayShape: const RoundSliderOverlayShape(overlayRadius: 16),
              ),
              child: Slider(
                value: value,
                max: enabled ? max : 1,
                semanticFormatterCallback: (v) =>
                    '${formatDuration(Duration(milliseconds: v.round()))} of ${formatDuration(widget.duration)}',
                onChangeStart: enabled
                    ? (v) => setState(() => _dragPosition = v)
                    : null,
                onChanged: enabled
                    ? (v) {
                        if (_dragPosition != null) {
                          setState(() => _dragPosition = v);
                        } else {
                          // Keyboard and accessibility adjustments have no drag start.
                          widget.onSeek(Duration(milliseconds: v.round()));
                        }
                      }
                    : null,
                onChangeEnd: enabled
                    ? (v) {
                        setState(() => _dragPosition = null);
                        widget.onSeek(Duration(milliseconds: v.round()));
                      }
                    : null,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _WaveformPainter extends CustomPainter {
  const _WaveformPainter({
    required this.fraction,
    required this.active,
    required this.inactive,
    required this.rtl,
  });

  final double fraction;
  final Color active;
  final Color inactive;
  final bool rtl;

  @override
  void paint(Canvas canvas, Size size) {
    final count = (size.width / 6).floor();
    if (count < 1) return;
    final spacing = size.width / count;
    final paint = Paint();
    for (var i = 0; i < count; i++) {
      final progress = (i + 0.5) / count;
      final x = (rtl ? 1 - progress : progress) * size.width;
      final height = 6.0 + ((i * 17 + i * i * 3) % 25);
      paint.color = progress <= fraction ? active : inactive;
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromCenter(
            center: Offset(x, size.height / 2),
            width: spacing * 0.55,
            height: height,
          ),
          const Radius.circular(2),
        ),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(_WaveformPainter oldDelegate) =>
      fraction != oldDelegate.fraction ||
      active != oldDelegate.active ||
      inactive != oldDelegate.inactive ||
      rtl != oldDelegate.rtl;
}
