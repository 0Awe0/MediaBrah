import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mediabrah/core/theme/cassette_theme.dart';
import 'package:mediabrah/widgets/waveform_seek_bar.dart';

void main() {
  testWidgets('dragging seeks once on release and labels time', (tester) async {
    final seeks = <Duration>[];
    await tester.pumpWidget(
      MaterialApp(
        theme: CassetteTheme.light(),
        home: Scaffold(
          body: WaveformSeekBar(
            position: const Duration(seconds: 10),
            duration: const Duration(seconds: 100),
            onSeek: seeks.add,
          ),
        ),
      ),
    );
    final slider = tester.widget<Slider>(find.byType(Slider));
    expect(slider.semanticFormatterCallback!(50000), '0:50 of 1:40');
    final bounds = tester.getRect(find.byType(Slider));
    final gesture = await tester.startGesture(
      Offset(bounds.left + 80, bounds.center.dy),
    );
    await gesture.moveTo(Offset(bounds.left + 400, bounds.center.dy));
    await tester.pump();
    expect(seeks, isEmpty);
    await gesture.up();
    await tester.pump();
    expect(seeks, hasLength(1));
    expect(seeks.single.inSeconds, inInclusiveRange(40, 60));
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'unknown duration disables seeking and out-of-range progress clamps',
    (tester) async {
      Future<void> mount(Duration duration) => tester.pumpWidget(
        MaterialApp(
          theme: CassetteTheme.light(),
          home: Scaffold(
            body: WaveformSeekBar(
              position: const Duration(seconds: 200),
              duration: duration,
              onSeek: (_) {},
            ),
          ),
        ),
      );
      await mount(Duration.zero);
      expect(tester.widget<Slider>(find.byType(Slider)).onChanged, isNull);
      await mount(const Duration(seconds: 100));
      expect(tester.widget<Slider>(find.byType(Slider)).value, 100000);
      expect(tester.takeException(), isNull);
    },
  );
}
