/// What the player should do after a track finishes.
typedef PlaybackAction = ({bool restart, int? next});

/// Pure queue-advance rules shared by the music player. Keeping them separate
/// makes shuffle, repeat and end-of-queue behaviour easy to test.
abstract final class PlaybackOrder {
  /// Decides the next step when the track at [current] completes.
  ///
  /// [randomValue] lets tests pick a deterministic shuffle target; production
  /// callers can omit it and get a time-seeded choice.
  static PlaybackAction nextAction({
    required int current,
    required int length,
    required bool shuffle,
    required bool repeatAll,
    required bool repeatOne,
    int? randomValue,
  }) {
    if (repeatOne) return (restart: true, next: null);
    if (length < 2) return (restart: false, next: null);

    if (shuffle) {
      final seed = randomValue ?? DateTime.now().microsecondsSinceEpoch;
      // Pick one of the other `length - 1` tracks, skipping the current one.
      var index = seed.abs() % (length - 1);
      if (index >= current) index += 1;
      return (restart: false, next: index);
    }

    if (current < length - 1) return (restart: false, next: current + 1);
    if (repeatAll) return (restart: false, next: 0);
    return (restart: false, next: null);
  }
}
