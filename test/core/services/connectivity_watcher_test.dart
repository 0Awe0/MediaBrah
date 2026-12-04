import 'dart:async';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mediabrah/core/services/connectivity_watcher.dart';

void main() {
  test(
    'transport events replace stale initial checks and stop after disposal',
    () async {
      final initial = Completer<List<ConnectivityResult>>();
      final changes = StreamController<List<ConnectivityResult>>(sync: true);
      final reports = <bool>[];
      final watcher = ConnectivityWatcher(
        reports.add,
        check: () => initial.future,
        changes: changes.stream,
      )..start();
      expect(reports, [false]);
      changes.add([ConnectivityResult.wifi]);
      initial.complete([ConnectivityResult.mobile]);
      await Future<void>.delayed(Duration.zero);
      expect(reports, [false, true]);
      changes.add([ConnectivityResult.ethernet]);
      expect(reports, [false, true]);
      changes.add([ConnectivityResult.vpn]);
      changes.add([ConnectivityResult.other]);
      expect(reports, [false, true, false]);
      changes.add([ConnectivityResult.wifi, ConnectivityResult.vpn]);
      expect(reports.last, isTrue);
      watcher.dispose();
      changes.add([ConnectivityResult.none]);
      expect(reports.last, isTrue);
      await changes.close();
    },
  );

  test('refresh failures hold the queue and later refresh recovers', () async {
    final changes = StreamController<List<ConnectivityResult>>();
    final reports = <bool>[];
    var fail = true;
    final watcher = ConnectivityWatcher(
      reports.add,
      check: () async {
        if (fail) throw StateError('No platform connection');
        return [ConnectivityResult.wifi];
      },
      changes: changes.stream,
    )..start();
    await watcher.refresh();
    expect(reports, [false]);
    fail = false;
    await watcher.refresh();
    expect(reports, [false, true]);
    watcher.dispose();
    await changes.close();
  });
}
