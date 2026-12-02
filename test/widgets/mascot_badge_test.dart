import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mediabrah/core/theme/cassette_colors.dart';
import 'package:mediabrah/core/theme/cassette_theme.dart';
import 'package:mediabrah/widgets/mascot_badge.dart';

void main() {
  testWidgets('the mascot paints every mood without errors', (tester) async {
    for (final mood in MascotMood.values) {
      await tester.pumpWidget(
        MaterialApp(
          theme: CassetteTheme.light(accent: CassettePalette.coral),
          home: Scaffold(
            body: Center(child: MascotBadge(size: 96, mood: mood)),
          ),
        ),
      );
      expect(find.byType(MascotBadge), findsOneWidget);
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets('the painter repaints when the mood changes', (tester) async {
    const painter = MascotFacePainter(
      ink: Color(0xFF000000),
      face: Color(0xFFFFFFFF),
      blush: Color(0xFFFFAAAA),
    );
    const other = MascotFacePainter(
      ink: Color(0xFF000000),
      face: Color(0xFFFFFFFF),
      blush: Color(0xFFFFAAAA),
      mood: MascotMood.excited,
    );

    expect(other.shouldRepaint(painter), isTrue);
    expect(painter.shouldRepaint(other), isTrue);
  });
}
