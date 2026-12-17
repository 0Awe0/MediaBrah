import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/links/media_link.dart';
import 'download_flow.dart';

/// Intake is mounted inside the shell, after the legal/lock gates. Incoming
/// links are offered for inspection; they never automatically start downloads.
class LinkIntake extends ConsumerStatefulWidget {
  const LinkIntake({super.key, required this.child});

  final Widget child;

  @override
  ConsumerState<LinkIntake> createState() => _LinkIntakeState();
}

class _LinkIntakeState extends ConsumerState<LinkIntake>
    with WidgetsBindingObserver {
  static const _shares = MethodChannel('mediabrah/share');
  final _pending = <({MediaLink link, bool shared})>[];
  String? _lastClipboard;
  bool _reading = false;
  bool _readAgain = false;
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    if (defaultTargetPlatform == TargetPlatform.android) {
      _shares.setMethodCallHandler((call) async {
        if (call.method == 'sharesAvailable') await _read();
      });
    }
    unawaited(_read());
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) unawaited(_read());
  }

  Future<void> _read() async {
    if (_reading) {
      _readAgain = true;
      return;
    }
    _reading = true;
    try {
      do {
        _readAgain = false;
        if (defaultTargetPlatform == TargetPlatform.android) {
          final texts = await _shares.invokeListMethod<String>(
            'takeSharedTexts',
          );
          if (!mounted) return;
          for (final text in texts ?? <String>[]) {
            _offer(text, shared: true);
          }
        } else if (defaultTargetPlatform == TargetPlatform.windows) {
          final data = await Clipboard.getData(Clipboard.kTextPlain);
          if (!mounted) return;
          final text = data?.text?.trim();
          if (text != _lastClipboard) {
            _lastClipboard = text;
            if (text != null) _offer(text, shared: false);
          }
        }
      } while (_readAgain && mounted);
    } on PlatformException {
      // Clipboard ownership can change during a read; retry on next focus.
    } on MissingPluginException {
      // Allows unsupported hosts to render the shell.
    } finally {
      _reading = false;
    }
  }

  void _offer(String text, {required bool shared}) {
    try {
      final link = MediaLinkParser.parse(text);
      if (_pending.any((entry) => entry.link.uri == link.uri)) return;
      setState(() => _pending.add((link: link, shared: shared)));
    } on FormatException {
      if (shared) {
        setState(
          () => _error = 'That share has no usable video or audio link.',
        );
      }
    }
  }

  Future<void> _inspect() async {
    if (_busy || _pending.isEmpty) return;
    final entry = _pending.first;
    setState(() => _busy = true);
    try {
      final queued = await inspectAndDownload(
        context,
        ref,
        entry.link.uri.toString(),
      );
      if (mounted && queued) setState(() => _pending.remove(entry));
    } catch (_) {
      if (mounted) {
        setState(() => _error = 'Could not inspect this link. Try again.');
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    if (defaultTargetPlatform == TargetPlatform.android) {
      _shares.setMethodCallHandler(null);
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final entry = _pending.firstOrNull;
    return Column(
      children: [
        if (entry != null || _error != null)
          SafeArea(
            bottom: false,
            child: MaterialBanner(
              content: Text(
                _error ??
                    '${entry!.shared ? 'Shared link' : 'Clipboard link'}: '
                        '${entry.link.displayHost}'
                        '${_pending.length > 1 ? ' (${_pending.length} waiting)' : ''}',
              ),
              actions: [
                TextButton(
                  onPressed: _busy
                      ? null
                      : () => setState(() {
                          if (_error != null) {
                            _error = null;
                          } else {
                            _pending.removeAt(0);
                          }
                        }),
                  child: const Text('Dismiss'),
                ),
                if (entry != null)
                  FilledButton(
                    onPressed: _busy ? null : _inspect,
                    child: Text(_busy ? 'Inspecting…' : 'Inspect link'),
                  ),
              ],
            ),
          ),
        Expanded(child: widget.child),
      ],
    );
  }
}
