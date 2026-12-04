import 'dart:async';

import 'package:connectivity_plus/connectivity_plus.dart';

/// Uses platform transport reports, not adapter names. Wi-Fi and Ethernet are
/// allowed; cellular, VPN-only, unknown and disconnected reports are held.
/// This detects transport availability, not Internet reachability.
class ConnectivityWatcher {
  ConnectivityWatcher(
    this.onChanged, {
    Future<List<ConnectivityResult>> Function()? check,
    Stream<List<ConnectivityResult>>? changes,
  }) : _check = check ?? Connectivity().checkConnectivity,
       _changes = changes ?? Connectivity().onConnectivityChanged;

  final void Function(bool allowed) onChanged;
  final Future<List<ConnectivityResult>> Function() _check;
  final Stream<List<ConnectivityResult>> _changes;
  StreamSubscription<List<ConnectivityResult>>? _subscription;
  bool _disposed = false;
  bool? _last;
  int _revision = 0;

  void start() {
    if (_disposed || _subscription != null) return;
    _report(false);
    _subscription = _changes.listen(
      (results) {
        _revision++;
        _report(_allowed(results));
      },
      onError: (Object _) {
        _revision++;
        _report(false);
      },
    );
    unawaited(refresh());
  }

  Future<void> refresh() async {
    if (_disposed) return;
    final revision = ++_revision;
    try {
      final results = await _check();
      if (revision == _revision) _report(_allowed(results));
    } catch (_) {
      if (revision == _revision) _report(false);
    }
  }

  static bool _allowed(List<ConnectivityResult> results) =>
      results.contains(ConnectivityResult.wifi) ||
      results.contains(ConnectivityResult.ethernet);

  void _report(bool allowed) {
    if (_disposed || _last == allowed) return;
    _last = allowed;
    onChanged(allowed);
  }

  void dispose() {
    _disposed = true;
    unawaited(_subscription?.cancel());
    _subscription = null;
  }
}
