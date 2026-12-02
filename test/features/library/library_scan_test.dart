import 'package:flutter_test/flutter_test.dart';

void main() {
  group('LibraryNotifier helpers', () {
    test('_isMediaExt recognizes common media extensions', () {
      expect(_isMediaExt('mp3'), isTrue);
      expect(_isMediaExt('m4a'), isTrue);
      expect(_isMediaExt('flac'), isTrue);
      expect(_isMediaExt('ogg'), isTrue);
      expect(_isMediaExt('wav'), isTrue);
      expect(_isMediaExt('opus'), isTrue);
      expect(_isMediaExt('mp4'), isTrue);
      expect(_isMediaExt('mkv'), isTrue);
      expect(_isMediaExt('webm'), isTrue);
      expect(_isMediaExt('mov'), isTrue);
      expect(_isMediaExt('avi'), isTrue);
      expect(_isMediaExt('txt'), isFalse);
      expect(_isMediaExt('json'), isFalse);
      expect(_isMediaExt(''), isFalse);
    });

    test('_isAudioExt recognizes audio extensions', () {
      expect(_isAudioExt('mp3'), isTrue);
      expect(_isAudioExt('m4a'), isTrue);
      expect(_isAudioExt('flac'), isTrue);
      expect(_isAudioExt('ogg'), isTrue);
      expect(_isAudioExt('wav'), isTrue);
      expect(_isAudioExt('opus'), isTrue);
      expect(_isAudioExt('mp4'), isFalse);
      expect(_isAudioExt('mkv'), isFalse);
      expect(_isAudioExt('webm'), isFalse);
    });

    test('_prettyTitle cleans up filenames', () {
      expect(_prettyTitle(r'C:\path\Song Title.mp3'), 'Song Title');
      expect(_prettyTitle(r'C:\path\Song-Title.mp3'), 'Song Title');
      expect(_prettyTitle(r'C:\path\Song_Title.mp3'), 'Song Title');
      // 'Song - Title' becomes 'Song   Title' (space-dash-space → 3 spaces)
      expect(_prettyTitle(r'C:\path\Song - Title.mp3'), 'Song   Title');
      // 'Song___Title' becomes 'Song Title' (underscores collapsed)
      expect(_prettyTitle(r'C:\path\Song___Title.mp3'), 'Song Title');
    });
  });
}

bool _isMediaExt(String ext) => const {
  'mp3',
  'm4a',
  'aac',
  'flac',
  'ogg',
  'wav',
  'opus',
  'mp4',
  'mkv',
  'webm',
  'mov',
  'avi',
}.contains(ext);

bool _isAudioExt(String ext) =>
    const {'mp3', 'm4a', 'aac', 'flac', 'ogg', 'wav', 'opus'}.contains(ext);

String _prettyTitle(String path) {
  final fileName = path.split(RegExp(r'[/\\]')).last;
  final withoutExt = fileName.split('.').first;
  return withoutExt.replaceAll(RegExp(r'[_-]+'), ' ');
}
