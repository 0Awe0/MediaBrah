import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/security/app_lock.dart';
import '../../core/security/biometrics.dart';
import '../../core/settings/app_preferences.dart';
import '../../core/theme/cassette_theme.dart';

/// Asks for the app-lock PIN (or biometrics) before revealing private tapes.
///
/// The vault reuses the app lock so there is only one secret to remember. It
/// returns `true` when the user authenticated, and `false` when the dialog was
/// cancelled or no app lock exists yet.
Future<bool> showVaultUnlockDialog(BuildContext context, WidgetRef ref) async {
  if (!AppLock.instance.isEnabledSync()) {
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('The vault needs a lock'),
        content: const Text(
          'Turn on App lock (PIN) in Settings first. The private vault uses '
          'that PIN to keep tapes off the shelf.',
        ),
        actions: [
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('Got it'),
          ),
        ],
      ),
    );
    return false;
  }

  final unlocked = await showDialog<bool>(
    context: context,
    builder: (_) => const _VaultUnlockDialog(),
  );
  return unlocked ?? false;
}

class _VaultUnlockDialog extends ConsumerStatefulWidget {
  const _VaultUnlockDialog();

  @override
  ConsumerState<_VaultUnlockDialog> createState() => _VaultUnlockDialogState();
}

class _VaultUnlockDialogState extends ConsumerState<_VaultUnlockDialog> {
  final TextEditingController _controller = TextEditingController();
  String? _error;
  bool _busy = false;
  bool _biometricBusy = false;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_busy) return;
    if (_controller.text.isEmpty) {
      setState(() => _error = 'Enter your PIN.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final result = await AppLock.instance.verify(_controller.text);
      if (!mounted) return;
      _controller.clear();
      if (result.matched) {
        Navigator.of(context).pop(true);
        return;
      }
      setState(() => _error = result.failureMessage);
    } catch (_) {
      if (mounted) setState(() => _error = 'Could not verify your PIN.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _useBiometrics() async {
    if (_biometricBusy) return;
    setState(() {
      _biometricBusy = true;
      _error = null;
    });
    final ok = await Biometrics.authenticate();
    if (!mounted) return;
    if (ok) {
      Navigator.of(context).pop(true);
      return;
    }
    setState(() {
      _biometricBusy = false;
      _error = 'Biometrics cancelled — enter your PIN.';
    });
  }

  @override
  Widget build(BuildContext context) {
    final c = context.cassette;
    final biometricsOn = ref.watch(appPreferencesProvider).biometricsEnabled;
    final busy = _busy || _biometricBusy;
    return AlertDialog(
      title: Row(
        children: [
          Icon(Icons.lock_rounded, color: c.accent),
          const SizedBox(width: 8),
          const Expanded(child: Text('Private vault')),
        ],
      ),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            'Your hidden tapes are kept off the shelf until you unlock.',
            style: Theme.of(context).textTheme.bodyMedium,
          ),
          const SizedBox(height: 16),
          TextField(
            controller: _controller,
            autofocus: true,
            obscureText: true,
            keyboardType: TextInputType.number,
            maxLength: 8,
            decoration: InputDecoration(hintText: 'PIN', errorText: _error),
            onSubmitted: (_) => _submit(),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: busy ? null : () => Navigator.of(context).pop(false),
          child: const Text('Cancel'),
        ),
        if (biometricsOn)
          OutlinedButton.icon(
            onPressed: busy ? null : _useBiometrics,
            icon: _biometricBusy
                ? const SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.fingerprint_rounded, size: 18),
            label: const Text('Biometrics'),
          ),
        FilledButton(
          onPressed: busy ? null : _submit,
          child: _busy
              ? const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Text('Unlock'),
        ),
      ],
    );
  }
}
