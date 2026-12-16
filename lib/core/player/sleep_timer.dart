import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

/// A sleep timer that outlives the full player route.
///
/// Android background playback and the Windows deck keep playing after the
/// route is popped, so the timer owns its countdown outside the screen state.
class SleepTimerState {
  const SleepTimerState({this.minutes});

  /// Chosen duration while a timer is armed, otherwise null.
  final int? minutes;

  bool get isActive => minutes != null;
}

class SleepTimerNotifier extends Notifier<SleepTimerState> {
  Timer? _timer;
  Future<void> Function()? _pause;

  @override
  SleepTimerState build() {
    ref.onDispose(() {
      _timer?.cancel();
      _timer = null;
      _pause = null;
    });
    return const SleepTimerState();
  }

  void start(int minutes, Future<void> Function() pause) {
    _timer?.cancel();
    if (minutes <= 0) {
      cancel();
      return;
    }
    _pause = pause;
    state = SleepTimerState(minutes: minutes);
    _timer = Timer(Duration(minutes: minutes), () async {
      _timer = null;
      final action = _pause;
      _pause = null;
      try {
        await action?.call();
      } catch (_) {
        // Playback may already be gone by the time the timer fires.
      }
      if (ref.mounted) state = const SleepTimerState();
    });
  }

  void cancel() {
    _timer?.cancel();
    _timer = null;
    _pause = null;
    if (ref.mounted) state = const SleepTimerState();
  }
}

final sleepTimerProvider =
    NotifierProvider<SleepTimerNotifier, SleepTimerState>(
      SleepTimerNotifier.new,
    );
