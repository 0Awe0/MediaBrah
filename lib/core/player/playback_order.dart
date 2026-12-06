import 'dart:math';

import 'package:just_audio/just_audio.dart';

extension MusicRepeatMode on LoopMode {
  LoopMode get nextMusicMode => switch (this) {
    LoopMode.off => LoopMode.all,
    LoopMode.all => LoopMode.one,
    LoopMode.one => LoopMode.off,
  };

  String get musicLabel => switch (this) {
    LoopMode.off => 'Off',
    LoopMode.all => 'All',
    LoopMode.one => 'One',
  };
}

typedef PlaybackAction = ({bool restart, String? next});

/// Queue traversal for the player that loads one track at a time.
abstract final class PlaybackOrder {
  /// Shuffle once, keeping the current tape at the start of this pass.
  static List<String> shuffled(
    List<String> queue,
    String current, {
    Random? random,
  }) {
    final others = queue.where((id) => id != current).toList()..shuffle(random);
    return [if (queue.contains(current)) current, ...others];
  }

  static PlaybackAction nextAction({
    required List<String> order,
    required String current,
    required LoopMode repeat,
  }) {
    if (repeat == LoopMode.one && order.contains(current)) {
      return (restart: true, next: null);
    }
    final next = adjacent(
      order: order,
      current: current,
      offset: 1,
      wrap: repeat == LoopMode.all,
    );
    return next == current
        ? (restart: true, next: null)
        : (restart: false, next: next);
  }

  static String? adjacent({
    required List<String> order,
    required String current,
    required int offset,
    required bool wrap,
  }) {
    final index = order.indexOf(current);
    if (index < 0) return null;
    final next = index + offset;
    if (wrap) return order[next % order.length];
    return next >= 0 && next < order.length ? order[next] : null;
  }
}
