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
  bool _checked = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _check());
  }

  Future<void> _check() async {
    if (_checked || !mounted) return;
    _checked = true;
    final accepted =
        LegalNoticeGate.acceptedOverride ??
        ref.read(appPreferencesProvider).legalAccepted;
    if (accepted) return;

    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) => PopScope(
        canPop: false,
        child: AlertDialog(
          title: Row(
            children: [
              const MascotBadge(size: 40, mood: MascotMood.happy),
              const SizedBox(width: CassetteSpace.sm),
              const Expanded(child: Text('Before we tape')),
            ],
          ),
          content: const SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  'MediaBrah is for personal use with content you own, have '
                  'permission to download, or that is Creative Commons / '
                  'public domain.',
                ),
                SizedBox(height: 12),
                Text(
                  'You are responsible for following each site\'s terms and '
                  'your local copyright law.',
                ),
                SizedBox(height: 12),
                Text('MediaBrah does not circumvent DRM-protected content.'),
              ],
            ),
          ),
          actions: [
            FilledButton(
              onPressed: () async {
                await ref
                    .read(appPreferencesProvider.notifier)
                    .acceptLegalNotice();
                if (dialogContext.mounted) {
                  Navigator.of(dialogContext).pop();
                }
              },
              child: const Text('Got it, let\'s tape'),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
