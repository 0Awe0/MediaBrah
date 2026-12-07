import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:mediabrah/core/subtitles/subtitle_sidecars.dart';
import 'package:path/path.dart' as p;

void main() {
  test(
    'loads language-suffixed SRT for audio and prefers a plain sidecar',
    () async {
      final dir = await Directory.systemTemp.createTemp('mediabrah-subtitles-');
      addTearDown(() => dir.delete(recursive: true));
      Future<void> caption(String name, String text) async {
        await File(p.join(dir.path, name))
            .writeAsString('1\n00:00:02,500 --> 00:00:04,000\n$text\n');
      }

      final audio = p.join(dir.path, 'My song.mp3');
      await caption('My song.live.en.srt', 'Different recording');
      expect(await SubtitleSidecars.read(audio), isEmpty);
      await caption('My song.es.srt', 'Other language');
      await caption('My song.en.auto.srt', 'Auto caption');
      await caption('My song.en-US.srt', 'Manual caption');
      final named = (await SubtitleSidecars.read(audio)).single;
      expect(named.text, 'Manual caption');
      expect(named.contains(const Duration(seconds: 3)), isTrue);
      expect(named.contains(const Duration(seconds: 5)), isFalse);

      await caption('My song.srt', 'Plain SRT');
      expect((await SubtitleSidecars.read(audio)).single.text, 'Plain SRT');
    },
  );
}
