import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:just_audio/just_audio.dart';
import 'package:mediabrah/core/player/playback_order.dart';

void main() {
  const queue = ['a', 'b', 'c', 'd'];

  test('repeat off advances in order and stops at the end', () {
    expect(
      PlaybackOrder.nextAction(
        order: queue,
        current: 'a',
        repeat: LoopMode.off,
      ),
      (restart: false, next: 'b'),
    );
    expect(
      PlaybackOrder.nextAction(
        order: queue,
        current: 'd',
        repeat: LoopMode.off,
      ),
      (restart: false, next: null),
    );
  });

  test('repeat all wraps the queue; repeat one restarts its current track', () {
    expect(
      PlaybackOrder.nextAction(
        order: queue,
        current: 'd',
        repeat: LoopMode.all,
      ),
      (restart: false, next: 'a'),
    );
    expect(
      PlaybackOrder.nextAction(
        order: queue,
        current: 'b',
        repeat: LoopMode.one,
      ),
      (restart: true, next: null),
    );
  });

  test('repeat all and repeat one restart a single-track queue', () {
    for (final mode in LoopMode.values) {
      expect(
        PlaybackOrder.nextAction(order: ['a'], current: 'a', repeat: mode),
        (restart: mode != LoopMode.off, next: null),
      );
    }
  });

  test('one shuffled pass visits every track once and honors repeat modes', () {
    final order = PlaybackOrder.shuffled(queue, 'c', random: Random(17));
    expect(order, unorderedEquals(queue));
    expect(order.first, 'c');

    final heard = <String>[];
    String? current = order.first;
    while (current != null) {
      expect(heard, isNot(contains(current)));
      heard.add(current);
      current = PlaybackOrder.nextAction(
        order: order,
        current: current,
        repeat: LoopMode.off,
      ).next;
    }
    expect(heard, order);
    expect(
      PlaybackOrder.nextAction(
        order: order,
        current: order.last,
        repeat: LoopMode.all,
      ).next,
      order.first,
    );
    expect(
      PlaybackOrder.nextAction(
        order: order,
        current: order[1],
        repeat: LoopMode.one,
      ).restart,
      isTrue,
    );
    expect(
      PlaybackOrder.adjacent(
        order: order,
        current: order[1],
        offset: -1,
        wrap: true,
      ),
      order.first,
    );
  });

  test('an empty or missing current track does not restart', () {
    expect(
      PlaybackOrder.nextAction(order: [], current: 'a', repeat: LoopMode.all),
      (restart: false, next: null),
    );
    expect(
      PlaybackOrder.nextAction(
        order: queue,
        current: 'x',
        repeat: LoopMode.one,
      ),
      (restart: false, next: null),
    );
  });

  group('newPass', () {
    test('keeps every tape and never opens with the finished one', () {
      for (var seed = 0; seed < 200; seed++) {
        final order = PlaybackOrder.newPass(
          queue,
          after: 'c',
          random: Random(seed),
        );
        expect(order, unorderedEquals(queue));
        expect(order.first, isNot('c'), reason: 'seed $seed');
      }
    });

    test('reaches every track in the first seat across passes', () {
      final openings = <String>{
        for (var seed = 0; seed < 200; seed++)
          PlaybackOrder.newPass(
            queue,
            after: 'c',
            random: Random(seed),
          ).first,
      };
      expect(openings, unorderedEquals(['a', 'b', 'd']));
    });

    test('handles repeated ids, a single tape and an empty queue', () {
      expect(PlaybackOrder.newPass([], after: 'a'), isEmpty);
      expect(PlaybackOrder.newPass(['a'], after: 'a', random: Random(3)), ['a']);
      final repeated = PlaybackOrder.newPass(
        ['a', 'b', 'a', 'b'],
        after: 'a',
        random: Random(9),
      );
      expect(repeated, unorderedEquals(['a', 'b', 'a', 'b']));
      expect(repeated.first, isNot('a'));
    });
  });
}
