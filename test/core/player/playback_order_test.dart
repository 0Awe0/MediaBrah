import 'package:flutter_test/flutter_test.dart';
import 'package:mediabrah/core/player/playback_order.dart';

void main() {
  PlaybackAction advance({
    int current = 0,
    int length = 3,
    bool shuffle = false,
    bool repeatAll = false,
    bool repeatOne = false,
    int? randomValue,
  }) {
    return PlaybackOrder.nextAction(
      current: current,
      length: length,
      shuffle: shuffle,
      repeatAll: repeatAll,
      repeatOne: repeatOne,
      randomValue: randomValue,
    );
  }

  test('plays the next track in order', () {
    expect(advance(current: 0).next, 1);
    expect(advance(current: 1).next, 2);
  });

  test('stops at the end unless repeat-all is on', () {
    expect(advance(current: 2).next, isNull);
    expect(advance(current: 2, repeatAll: true).next, 0);
  });

  test('repeat-one restarts the same track', () {
    final action = advance(current: 1, repeatOne: true);
    expect(action.restart, isTrue);
    expect(action.next, isNull);
  });

  test('a single track stops instead of looping', () {
    final action = advance(length: 1);
    expect(action.restart, isFalse);
    expect(action.next, isNull);
  });

  test('shuffle never picks the current track', () {
    for (var seed = 0; seed < 20; seed++) {
      final action = advance(current: 1, shuffle: true, randomValue: seed);
      expect(action.next, isNot(1));
      expect(action.next, inInclusiveRange(0, 2));
    }
  });

  test('shuffle still respects repeat-one', () {
    expect(advance(shuffle: true, repeatOne: true).restart, isTrue);
  });
}
