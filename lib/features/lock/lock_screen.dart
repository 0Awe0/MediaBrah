import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/settings/app_preferences.dart';
import '../../core/theme/cassette_theme.dart';
import 'lock_provider.dart';

class LockScreen extends ConsumerStatefulWidget {
  const LockScreen({super.key});

  @override
  ConsumerState<LockScreen> createState() => _LockScreenState();
}

class _LockScreenState extends ConsumerState<LockScreen> {
  final TextEditingController _controller = TextEditingController();
  String? _error;
  bool _busy = false;
  bool _biometricBusy = false;
  bool _triedBiometric = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _tryBiometric());
  }

  Future<void> _tryBiometric() async {
    if (_triedBiometric) return;
    _triedBiometric = true;
    final enabled = ref.read(appPreferencesProvider).biometricsEnabled;
    if (!enabled) return;

    setState(() => _biometricBusy = true);
    final ok = await ref.read(lockProvider.notifier).unlockWithBiometrics();
    if (!mounted) return;
    setState(() => _biometricBusy = false);
    if (!ok) {
      setState(() => _error = 'Biometrics cancelled — enter your PIN.');
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final result = await ref
          .read(lockProvider.notifier)
          .unlock(_controller.text);
      if (!mounted) return;
      _controller.clear();
      if (!result.matched) setState(() => _error = result.failureMessage);
    } catch (_) {
      if (mounted) setState(() => _error = 'Could not verify your PIN.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.cassette;
    final biometricsOn = ref.watch(appPreferencesProvider).biometricsEnabled;
    return Scaffold(
      backgroundColor: c.background,
      body: SafeArea(
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(32),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.lock_rounded, size: 64, color: c.accent),
                const SizedBox(height: 16),
                Text(
                  'MediaBrah is locked',
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                const SizedBox(height: 24),
                TextField(
                  controller: _controller,
                  obscureText: true,
                  keyboardType: TextInputType.number,
                  maxLength: 8,
                  textAlign: TextAlign.center,
                  decoration: InputDecoration(
                    hintText: 'PIN',
                    errorText: _error,
                  ),
                  onSubmitted: (_) => _submit(),
                ),
                const SizedBox(height: 16),
                FilledButton(
                  onPressed: _busy ? null : _submit,
                  child: _busy
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Text('Unlock'),
                ),
                if (biometricsOn) ...[
                  const SizedBox(height: 8),
                  OutlinedButton.icon(
                    onPressed: _biometricBusy ? null : _tryBiometric,
                    icon: _biometricBusy
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.fingerprint_rounded),
                    label: const Text('Use biometrics'),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Wraps the app and shows the lock screen when needed.
class LockGate extends ConsumerWidget {
  const LockGate({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final lock = ref.watch(lockProvider);
    if (!lock.checked) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    if (lock.locked) return const LockScreen();
    return child;
  }
}
