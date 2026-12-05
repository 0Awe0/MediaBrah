import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mediabrah/features/player/player_keyboard_surface.dart';

void main() {
  testWidgets(
    'rebuilds preserve focused controls and Space activates only them',
    (tester) async {
      var shortcuts = 0;
      var activations = 0;
      final buttonFocus = FocusNode();
      addTearDown(buttonFocus.dispose);
      Widget buildPlayer() => MaterialApp(
        home: PlayerKeyboardSurface(
          onKey: (key) {
            if (key != LogicalKeyboardKey.space) return false;
            shortcuts++;
            return true;
          },
          onRevealControls: () {},
          child: Scaffold(
            body: TextButton(
              focusNode: buttonFocus,
              onPressed: () => activations++,
              child: Text('Control $activations'),
            ),
          ),
        ),
      );

      await tester.pumpWidget(buildPlayer());
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.space);
      expect(shortcuts, 1);
      buttonFocus.requestFocus();
      await tester.pump();
      await tester.pumpWidget(buildPlayer());
      await tester.pump();
      expect(buttonFocus.hasPrimaryFocus, isTrue);
      await tester.sendKeyEvent(LogicalKeyboardKey.space);
      await tester.pump();
      expect(activations, 1);
      expect(shortcuts, 1);
    },
  );

  testWidgets('Tab reveals controls and modified shortcuts are ignored', (
    tester,
  ) async {
    var reveals = 0;
    final keys = <LogicalKeyboardKey>[];
    await tester.pumpWidget(
      MaterialApp(
        home: PlayerKeyboardSurface(
          onKey: (key) {
            keys.add(key);
            return false;
          },
          onRevealControls: () => reveals++,
          child: const Scaffold(body: Text('Player')),
        ),
      ),
    );
    await tester.pump();
    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyF);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    expect(keys, isNot(contains(LogicalKeyboardKey.keyF)));
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    expect(reveals, 1);
  });
}
