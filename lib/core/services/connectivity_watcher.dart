import 'dart:async';
import 'dart:io';

/// Watches the machine's network interfaces and reports whether the current
/// connection is likely Wi-Fi (or wired). Mobile data counts as "not Wi-Fi" so
/// the queue's Wi-Fi-only setting can actually hold downloads.
///
/// This deliberately avoids a platform plugin: interface names are stable
/// enough for Android's `wlan0`/`rmnet*` and Windows' `Wi-Fi`/`Ethernet`
/// adapters, and unknown interfaces are treated as allowed rather than
/// blocking the user.
class ConnectivityWatcher {
  ConnectivityWatcher(this.onChanged);

  final void Function(bool allowed) onChanged;
  Timer? _timer;
  bool? _last;

  void start() {
    unawaited(_check());
    _timer ??= Timer.periodic(const Duration(seconds: 4), (_) => _check());
  }

  void dispose() {
    _timer?.cancel();
    _timer = null;
  }

  Future<void> _check() async {
    bool allowed;
    try {
      final interfaces = await NetworkInterface.list(
        includeLoopback: false,
        includeLinkLocal: false,
        type: InternetAddressType.IPv4,
      );
      if (interfaces.isEmpty) {
        allowed = false;
      } else {
        final names = interfaces
            .map((interface) => interface.name.toLowerCase())
            .toList(growable: false);
        final wifi = names.any(
          (name) =>
              name.contains('wlan') ||
              name.contains('wi-fi') ||
              name.contains('wifi'),
        );
        final wired = names.any(
          (name) =>
              name.contains('ethernet') ||
              name.startsWith('eth') ||
              name.startsWith('en'),
        );
        final mobile = names.any(
          (name) =>
              name.startsWith('rmnet') ||
              name.contains('ccmni') ||
              name.contains('cellular') ||
              name.startsWith('wwan') ||
              name.contains('mobile'),
        );
        allowed = wifi || wired || !mobile;
      }
    } catch (_) {
      // If the OS will not list interfaces, do not block downloads.
      allowed = true;
    }

    if (_last == allowed) return;
    _last = allowed;
    onChanged(allowed);
  }
}
