import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mediabrah/features/player/music_keyboard_controls.dart';

void main() {
  testWidgets('music shortcuts dispatch once and stop while loading', (
    tester,
  ) async {
    final events = <String>[];
    Widget player(bool enabled) => MaterialApp(
      home: MusicKeyboardControls(
        enabled: enabled,
        onTogglePlay: () => events.add('play'),
        onSeek: (offset) => events.add('seek ${offset.inSeconds}'),
        onNext: () => events.add('next'),
        onPrevious: () => events.add('previous'),
        child: const Scaffold(body: Text('Music')),
      ),
    );
    await tester.pumpWidget(player(true));
    await tester.pump();
    for (final key in [
      LogicalKeyboardKey.space,
      LogicalKeyboardKey.arrowLeft,
      LogicalKeyboardKey.arrowRight,
      LogicalKeyboardKey.keyN,
      LogicalKeyboardKey.keyP,
    ]) {
      await tester.sendKeyEvent(key);
    }
    expect(events, ['play', 'seek -10', 'seek 10', 'next', 'previous']);
    events.clear();
    await tester.pumpWidget(player(false));
    await tester.sendKeyEvent(LogicalKeyboardKey.space);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyN);
    expect(events, isEmpty);
  });

  testWidgets('typing and a modal dialog cannot trigger playback', (
    tester,
  ) async {
    final focus = FocusNode();
    addTearDown(focus.dispose);
    var actions = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: MusicKeyboardControls(
          enabled: true,
          onTogglePlay: () => actions++,
          onSeek: (_) => actions++,
          onNext: () => actions++,
          child: Scaffold(body: TextField(focusNode: focus)),
        ),
      ),
    );
    await tester.pump();
    focus.requestFocus();
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.keyN);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
    expect(actions, 0);
    final context = tester.element(find.byType(TextField));
    showDialog<void>(
      context: context,
      builder: (_) => const AlertDialog(content: Text('Dialog')),
    );
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.space);
    expect(actions, 0);
  });
}
