import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/security/app_lock.dart';
import '../../core/security/biometrics.dart';

class LockState {
  const LockState({
    this.locked = false,
    this.enabled = false,
    this.checked = false,
  });
  final bool locked;
  final bool enabled;
  final bool checked;

  LockState copyWith({bool? locked, bool? enabled, bool? checked}) {
    return LockState(
      locked: locked ?? this.locked,
      enabled: enabled ?? this.enabled,
      checked: checked ?? this.checked,
    );
  }
}

class LockNotifier extends Notifier<LockState> {
  @override
  LockState build() {
    final enabled = AppLock.instance.isEnabledSync();
    return LockState(locked: enabled, enabled: enabled, checked: true);
  }

  Future<void> refresh() async {
    final enabled = AppLock.instance.isEnabledSync();
    state = LockState(locked: enabled, enabled: enabled, checked: true);
  }

  Future<PinVerification> unlock(String pin) async {
    final result = await AppLock.instance.verify(pin);
    if (result.matched) {
      state = state.copyWith(locked: false);
    }
    return result;
  }

  Future<bool> unlockWithBiometrics() async {
    if (await Biometrics.authenticate()) {
      state = state.copyWith(locked: false);
      return true;
    }
    return false;
  }

  Future<void> lock() async {
    if (state.enabled) state = state.copyWith(locked: true);
  }
}

final lockProvider = NotifierProvider<LockNotifier, LockState>(
  LockNotifier.new,
);
