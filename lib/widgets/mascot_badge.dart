import 'package:material_ui/material_ui.dart';

import '../core/theme/cassette_theme.dart';
import '../core/theme/cassette_tokens.dart';

/// The expressions the mascot can wear. Each mood tweaks only the eyes and
/// mouth, so the headphones and cheeks stay consistent across the app.
enum MascotMood { happy, excited, sleepy, thinking, sad }

/// The round, headphone-wearing MediaBrah mascot on its coral rounded square.
class MascotBadge extends StatelessWidget {
  const MascotBadge({
    super.key,
    this.size = 44,
    this.showHeadphones = true,
    this.mood = MascotMood.happy,
    this.semanticLabel = 'MediaBrah mascot',
  });

  final double size;
  final bool showHeadphones;
  final MascotMood mood;
  final String semanticLabel;

  @override
  Widget build(BuildContext context) {
    final c = context.cassette;

    return Semantics(
      image: true,
      label: semanticLabel,
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          color: c.accentBright,
          borderRadius: BorderRadius.circular(size * 0.27),
          border: Border.all(color: c.outline, width: CassetteStroke.regular),
        ),
        child: CustomPaint(
          painter: MascotFacePainter(
            ink: c.outline,
            face: c.creamWhite,
            blush: c.blush,
            showHeadphones: showHeadphones,
            mood: mood,
          ),
        ),
      ),
    );
  }
}

/// Paints the mascot face: cream circle, headphone band and cups, dot eyes,
/// rosy cheeks and a small smile. Coordinates are relative to the badge size
/// so the same painter works from 24px chips to 160px empty states.
class MascotFacePainter extends CustomPainter {
  const MascotFacePainter({
    required this.ink,
    required this.face,
    required this.blush,
    this.showHeadphones = true,
    this.mood = MascotMood.happy,
  });

  final Color ink;
  final Color face;
  final Color blush;
  final bool showHeadphones;
  final MascotMood mood;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height * 0.56);
    final radius = size.width * 0.31;

    canvas.drawCircle(center, radius, Paint()..color = face);

    if (showHeadphones) {
      final band = Paint()
        ..color = ink
        ..style = PaintingStyle.stroke
        ..strokeWidth = size.width * 0.06
        ..strokeCap = StrokeCap.round;
      canvas.drawArc(
        Rect.fromCircle(center: center, radius: size.width * 0.34),
        3.34,
        2.75,
        false,
        band,
      );

      final cup = Paint()..color = ink;
      final cupWidth = size.width * 0.11;
      final cupHeight = size.width * 0.28;
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(
            size.width * 0.075,
            size.height * 0.42,
            cupWidth,
            cupHeight,
          ),
          Radius.circular(cupWidth / 2),
        ),
        cup,
      );
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(
            size.width * 0.815,
            size.height * 0.42,
            cupWidth,
            cupHeight,
          ),
          Radius.circular(cupWidth / 2),
        ),
        cup,
      );
    }

    // Rosy cheeks behind the eyes.
    final cheek = Paint()..color = blush;
    canvas.drawOval(
      Rect.fromCenter(
        center: Offset(
          center.dx - size.width * 0.17,
          center.dy + size.height * 0.075,
        ),
        width: size.width * 0.15,
        height: size.height * 0.10,
      ),
      cheek,
    );
    canvas.drawOval(
      Rect.fromCenter(
        center: Offset(
          center.dx + size.width * 0.17,
          center.dy + size.height * 0.075,
        ),
        width: size.width * 0.15,
        height: size.height * 0.10,
      ),
      cheek,
    );

    final eye = Paint()..color = ink;
    final eyeRadius = size.width * (mood == MascotMood.excited ? 0.055 : 0.035);
    final leftEye = Offset(center.dx - size.width * 0.105, center.dy);
    final rightEye = Offset(center.dx + size.width * 0.105, center.dy);

    final eyeStroke = Paint()
      ..color = ink
      ..style = PaintingStyle.stroke
      ..strokeWidth = size.width * 0.04
      ..strokeCap = StrokeCap.round;

    switch (mood) {
      case MascotMood.happy:
      case MascotMood.excited:
      case MascotMood.sad:
        canvas.drawCircle(leftEye, eyeRadius, eye);
        canvas.drawCircle(rightEye, eyeRadius, eye);
      case MascotMood.sleepy:
        // Downward lids read as closed eyes.
        for (final eyeCenter in [leftEye, rightEye]) {
          canvas.drawArc(
            Rect.fromCenter(
              center: eyeCenter,
              width: size.width * 0.12,
              height: size.height * 0.09,
            ),
            0.3,
            2.54,
            false,
            eyeStroke,
          );
        }
      case MascotMood.thinking:
        canvas.drawCircle(leftEye, eyeRadius, eye);
        canvas.drawLine(
          Offset(rightEye.dx - size.width * 0.055, rightEye.dy),
          Offset(rightEye.dx + size.width * 0.055, rightEye.dy),
          eyeStroke,
        );
    }

    final mouth = Paint()
      ..color = ink
      ..style = PaintingStyle.stroke
      ..strokeWidth = size.width * 0.045
      ..strokeCap = StrokeCap.round;

    switch (mood) {
      case MascotMood.happy:
        canvas.drawArc(
          Rect.fromCenter(
            center: Offset(center.dx, center.dy + size.height * 0.055),
            width: size.width * 0.17,
            height: size.height * 0.13,
          ),
          0.25,
          2.64,
          false,
          mouth,
        );
      case MascotMood.excited:
        // A little open "wheee" mouth.
        canvas.drawOval(
          Rect.fromCenter(
            center: Offset(center.dx, center.dy + size.height * 0.09),
            width: size.width * 0.15,
            height: size.height * 0.15,
          ),
          Paint()..color = ink,
        );
      case MascotMood.sleepy:
        canvas.drawLine(
          Offset(center.dx - size.width * 0.045, center.dy + size.height * 0.1),
          Offset(center.dx + size.width * 0.045, center.dy + size.height * 0.1),
          mouth,
        );
      case MascotMood.thinking:
        canvas.drawLine(
          Offset(center.dx - size.width * 0.02, center.dy + size.height * 0.1),
          Offset(
            center.dx + size.width * 0.075,
            center.dy + size.height * 0.085,
          ),
          mouth,
        );
      case MascotMood.sad:
        canvas.drawArc(
          Rect.fromCenter(
            center: Offset(center.dx, center.dy + size.height * 0.14),
            width: size.width * 0.17,
            height: size.height * 0.13,
          ),
          3.39,
          2.64,
          false,
          mouth,
        );
    }
  }

  @override
  bool shouldRepaint(covariant MascotFacePainter oldDelegate) {
    return oldDelegate.ink != ink ||
        oldDelegate.face != face ||
        oldDelegate.blush != blush ||
        oldDelegate.showHeadphones != showHeadphones ||
        oldDelegate.mood != mood;
  }
}
