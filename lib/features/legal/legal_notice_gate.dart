import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/settings/app_preferences.dart';
import '../../core/theme/cassette_tokens.dart';
import '../../widgets/mascot_badge.dart';

/// Shows the legal and safety notice once, before the rest of the app becomes
/// usable. Acceptance is persisted in `settings.json`.
class LegalNoticeGate extends ConsumerStatefulWidget {
  const LegalNoticeGate({super.key, required this.child});

  final Widget child;

  /// Tests can bypass the notice so they do not need to dismiss it.
  @visibleForTesting
  static bool? acceptedOverride;

  @override
  ConsumerState<LegalNoticeGate> createState() => _LegalNoticeGateState();
}

class _LegalNoticeGateState extends ConsumerState<LegalNoticeGate> {
  String? _error;

  @override
  Widget build(BuildContext context) {
    final accepted =
        LegalNoticeGate.acceptedOverride ??
        ref.watch(appPreferencesProvider).legalAccepted;
    if (accepted) return widget.child;

    // MaterialApp.builder is above the router's Navigator. Render the gate
    // directly here rather than attempting to push a dialog through it.
    return Scaffold(
      body: PopScope(
        canPop: false,
        child: AlertDialog(
          title: Row(
            children: [
              const MascotBadge(size: 40, mood: MascotMood.happy),
              const SizedBox(width: CassetteSpace.sm),
              const Expanded(child: Text('Before we tape')),
            ],
          ),
          content: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text(
                  'MediaBrah is for personal use with content you own, have '
                  'permission to download, or that is Creative Commons / '
                  'public domain.',
                ),
                const SizedBox(height: 12),
                const Text(
                  'You are responsible for following each site\'s terms and '
                  'your local copyright law.',
                ),
                const SizedBox(height: 12),
                const Text(
                  'MediaBrah does not circumvent DRM-protected content.',
                ),
                if (_error != null) ...[
                  const SizedBox(height: 12),
                  Text(
                    _error!,
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.error,
                    ),
                  ),
                ],
              ],
            ),
          ),
          actions: [
            FilledButton(
              onPressed: () async {
                try {
                  await ref
                      .read(appPreferencesProvider.notifier)
                      .acceptLegalNotice();
                } catch (_) {
                  if (!mounted) return;
                  setState(() {
                    _error = 'Could not save your acknowledgement. Please try again.';
                  });
                }
              },
              child: const Text('Got it, let\'s tape'),
            ),
          ],
        ),
      ),
    );
  }
}
