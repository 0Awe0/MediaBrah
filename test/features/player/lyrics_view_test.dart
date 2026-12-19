import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mediabrah/core/models/audio_tags.dart';
import 'package:mediabrah/core/models/media_item.dart';
import 'package:mediabrah/core/theme/cassette_theme.dart';
import 'package:mediabrah/features/player/lyrics_view.dart';

void main() {
  testWidgets(
    'lyrics follow playback, seek on tap and pause follow while browsing',
    (tester) async {
      final time = StreamController<Duration>.broadcast();
      addTearDown(time.close);
      Duration? sought;
      final text = [for (var i = 10; i < 55; i++) '[00:$i.00]Line $i']
          .join('\n');
      await tester.pumpWidget(
        MaterialApp(
          theme: CassetteTheme.light(),
          home: Scaffold(
            body: LyricsView(
              item: MediaItem(
                id: 'song',
                title: 'Song',
                kind: MediaKind.audio,
                format: 'mp3',
                createdAt: DateTime(2026),
                localPath: '',
                audioTags: AudioTags.fromMap({'lyrics-eng': text}),
              ),
              timeline: time.stream,
              position: () => const Duration(seconds: 10),
              onSeek: (position) => sought = position,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Line 12'));
      expect(sought, const Duration(seconds: 12));
      time.add(const Duration(seconds: 40));
      await tester.pumpAndSettle();
      expect(find.text('Line 40').hitTestable(), findsOneWidget);
      await tester.drag(find.text('Line 40'), const Offset(0, 290));
      await tester.pumpAndSettle();
      expect(find.text('Follow lyrics'), findsOneWidget);
      time.add(const Duration(seconds: 20));
      await tester.pumpAndSettle();
      expect(find.text('Line 20').hitTestable(), findsNothing);
      await tester.tap(find.text('Follow lyrics'));
      await tester.pumpAndSettle();
      expect(find.text('Line 20').hitTestable(), findsOneWidget);
    },
  );
}
